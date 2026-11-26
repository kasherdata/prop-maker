"""Work-around for two AMD (ROCm) math-library bugs that break ComfyUI's 3D tools
(TRELLIS.2 / Pixal3D) on new Radeon cards like the RX 9060 XT / 9070 XT.

How to install: copy this whole folder (amd_rocm_fix) into ComfyUI's
custom_nodes folder and restart ComfyUI. Delete it there to undo.
See README.md, "AMD cards".

1. Wrong answers for very big calculations. The ROCm 7.2 libraries bundled with
   ComfyUI's AMD build return wrong numbers (no error) for matrix maths with more
   than 2^19 rows or more than 65536 batches. In the 3D tools this gives scrambled
   colors, spiky shapes and missing parts. Fix: split those calculations into
   pieces of 65536. It only switches on if a quick check at startup finds the bug,
   so it turns itself off once a fixed ROCm is installed.
   Reported in github.com/Comfy-Org/ComfyUI/issues/17401 (ROCm/TheRock#8554, #9552).

2. Crash in the "unwrap" step (UnwrapMesh): HIPBLAS_STATUS_ALLOC_FAILED in a
   batched double-precision solve. Fix: do that solve on the processor instead.
   Reported in github.com/Comfy-Org/ComfyUI/issues/16124; the same idea is
   proposed in pull request #16126.

Does nothing on NVIDIA cards or without ROCm. Adds no nodes.
"""

import logging

import torch
import torch.nn.functional as F

NODE_CLASS_MAPPINGS = {}
NODE_DISPLAY_NAME_MAPPINGS = {}

CHUNK = 65536
_log = logging.getLogger("amd_rocm_fix")


def _gemm_is_broken(dev):
    g = torch.Generator().manual_seed(0)
    a = torch.randn(CHUNK + 1, 4, 4, generator=g)
    b = torch.randn(CHUNK + 1, 4, 4, generator=g)
    x = torch.randn(524289, 8, generator=g)
    w = torch.randn(4, 8, generator=g)
    bad_bmm = not torch.allclose(torch.bmm(a.to(dev), b.to(dev)).cpu(), torch.bmm(a, b), atol=1e-3)
    bad_mm = not torch.allclose(F.linear(x.to(dev), w.to(dev)).cpu(), x @ w.T, atol=1e-3)
    return bad_bmm or bad_mm


def _install_chunking():
    orig_linear = F.linear
    orig_bmm = torch.bmm
    orig_matmul = torch.matmul
    orig_einsum = torch.einsum

    def linear(input, weight, bias=None):
        if input.is_cuda and input.dim() >= 2:
            rows = input.numel() // input.shape[-1]
            if rows > CHUNK:
                flat = input.reshape(rows, input.shape[-1])
                out = torch.cat([orig_linear(flat[s:s + CHUNK], weight, bias)
                                 for s in range(0, rows, CHUNK)])
                return out.reshape(*input.shape[:-1], out.shape[-1])
        return orig_linear(input, weight, bias)

    def bmm(a, b, *args, **kwargs):
        if args or kwargs or not a.is_cuda or a.shape[0] <= CHUNK:
            return orig_bmm(a, b, *args, **kwargs)
        return torch.cat([orig_bmm(a[s:s + CHUNK], b[s:s + CHUNK]) for s in range(0, a.shape[0], CHUNK)])

    def matmul(a, b, *args, **kwargs):
        if (args or kwargs or not isinstance(a, torch.Tensor) or not isinstance(b, torch.Tensor)
                or not a.is_cuda or a.dim() < 2 or a.shape[0] <= CHUNK):
            return orig_matmul(a, b, *args, **kwargs)
        if b.dim() <= 2:
            # rows of a times one matrix
            return torch.cat([orig_matmul(a[s:s + CHUNK], b) for s in range(0, a.shape[0], CHUNK)])
        if a.dim() >= 3 and b.shape[0] == a.shape[0]:
            # same leading batch on both sides
            return torch.cat([orig_matmul(a[s:s + CHUNK], b[s:s + CHUNK]) for s in range(0, a.shape[0], CHUNK)])
        return orig_matmul(a, b)

    def einsum(*args, **kwargs):
        if (kwargs or len(args) < 2 or not isinstance(args[0], str)
                or not all(isinstance(t, torch.Tensor) for t in args[1:])):
            return orig_einsum(*args, **kwargs)
        eq, ops = args[0].replace(" ", ""), args[1:]
        if "->" not in eq or "." in eq or not ops[0].is_cuda or ops[0].dim() == 0 or ops[0].shape[0] <= CHUNK:
            return orig_einsum(*args)
        ins, out = eq.split("->")
        terms = ins.split(",")
        lead = terms[0][:1]
        # Only split when every operand and the result share the same first index.
        if not lead or not out.startswith(lead) or not all(t.startswith(lead) for t in terms):
            return orig_einsum(*args)
        n = ops[0].shape[0]
        return torch.cat([orig_einsum(eq, *[o[s:s + CHUNK] for o in ops]) for s in range(0, n, CHUNK)])

    F.linear = linear
    torch.nn.functional.linear = linear
    torch.bmm = bmm
    torch.matmul = matmul
    torch.einsum = einsum


def _install_cpu_solve():
    orig_solve = torch.linalg.solve

    def solve(A, B, *args, **kwargs):
        # Batched double-precision solves crash in hipBLAS (fixed workspace); the
        # processor does them reliably.
        if (isinstance(A, torch.Tensor) and A.is_cuda and A.dtype == torch.float64
                and A.dim() >= 3 and not args and not kwargs):
            return orig_solve(A.cpu(), B.cpu()).to(A.device)
        return orig_solve(A, B, *args, **kwargs)

    torch.linalg.solve = solve


try:
    if torch.version.hip is not None and torch.cuda.is_available():
        _install_cpu_solve()
        if _gemm_is_broken(torch.device("cuda")):
            _install_chunking()
            _log.warning("amd_rocm_fix: this ROCm gets big matrix maths wrong; splitting it into pieces of %d.", CHUNK)
        else:
            _log.warning("amd_rocm_fix: big matrix maths checked OK; no splitting needed.")
        _log.warning("amd_rocm_fix: batched double-precision solves run on the processor.")
except Exception as e:  # never stop ComfyUI from starting
    _log.warning("amd_rocm_fix: not installed (%s)", e)
