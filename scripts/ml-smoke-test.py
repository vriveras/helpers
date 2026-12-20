r"""ML environment smoke test, shared by every AI setup script (Mac, WSL, Windows).

Checks that PyTorch sees the GPU (CUDA or Apple MPS), then trains a small looped
transformer — one weight-tied block applied n_loops times — on a copy task and
confirms the loss drops. Also runs it at a deeper loop count at test time, which is
what looped / recurrent-depth models are for.

Run:  ~/.venvs/ml/bin/python ml-smoke-test.py        (Windows: ~\.venvs\ml\Scripts\python.exe)
Exit code 0 = passed.
"""
import sys
import time

import torch
import torch.nn as nn


def pick_device() -> str:
    if torch.cuda.is_available():
        return "cuda"
    if torch.backends.mps.is_available():
        return "mps"
    return "cpu"


class Looped(nn.Module):
    """One shared transformer block applied n_loops times."""

    def __init__(self, vocab=64, d=128, heads=4, n_loops=8):
        super().__init__()
        self.emb = nn.Embedding(vocab, d)
        self.block = nn.TransformerEncoderLayer(
            d, heads, 4 * d, dropout=0.0, batch_first=True, norm_first=True
        )
        self.n_loops = n_loops
        self.head = nn.Linear(d, vocab)

    def forward(self, x, n_loops=None):
        h = self.emb(x)
        for _ in range(n_loops or self.n_loops):
            h = self.block(h)
        return self.head(h)


def main() -> int:
    dev = pick_device()
    print(f"  PyTorch {torch.__version__}")
    if dev == "cuda":
        print(f"  CUDA {torch.version.cuda} · {torch.cuda.get_device_name(0)}")
    elif dev == "mps":
        print("  Apple GPU (MPS)")
    else:
        print("  No GPU found — running on CPU")

    x = torch.randn(1024, 1024, device=dev)
    print(f"  Matmul on {dev} OK: {tuple((x @ x.T).shape)}")

    torch.manual_seed(0)
    model = Looped().to(dev)
    opt = torch.optim.AdamW(model.parameters(), lr=3e-3)
    t0 = time.time()
    first = last = 0.0
    for step in range(60):
        batch = torch.randint(0, 64, (32, 32), device=dev)
        loss = nn.functional.cross_entropy(model(batch).reshape(-1, 64), batch.reshape(-1))
        opt.zero_grad()
        loss.backward()
        opt.step()
        if step == 0:
            first = loss.item()
    last = loss.item()
    with torch.no_grad():
        model(torch.randint(0, 64, (4, 32), device=dev), n_loops=16)
    print(f"  Looped transformer (8 loops, test at 16): device={dev}  "
          f"loss {first:.2f} → {last:.2f}  ({time.time() - t0:.1f}s, 60 steps)")
    if not last < first:
        print("  FAILED: loss did not decrease")
        return 1
    print(f"SMOKE_TEST_DEVICE={dev}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
