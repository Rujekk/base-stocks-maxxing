#!/usr/bin/env python3
"""BaseGuard Equity Agent — autonomous portfolio agent for the AgenticStockVault.

Strategy: momentum + volatility-adjusted risk parity over the oracle's price
history. Every decision produces a human-readable reasoning log; the vault
stores keccak256(reasoning) on-chain as an audit anchor.

The agent is BOUNDED: it can only call AgenticStockVault.executeAgentRebalance,
and the vault reverts any proposal that violates the on-chain policy
(allocation cap, circuit breaker, cooldown). This script also demonstrates two
deliberate violations so the guardrail blocks are visible on Basescan as real
reverted transactions.

Requires: web3 (agent/.venv). Key read from the sealed keys file, never printed.
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.expanduser("~/workspace/tools/pylibs"))
from Crypto.Hash import keccak  # noqa: E402
from web3 import Web3  # noqa: E402

ROOT = os.path.expanduser("~/workspace/base-stocks-maxxing")
KEYS = os.path.expanduser("~/workspace/base-stocks-maxxing-keys/deployer.env")
RPC = "https://sepolia.base.org"

MIN_ABI = {
    "MockToken": [
        "function faucet()",
        "function approve(address,uint256) returns (bool)",
        "function balanceOf(address) view returns (uint256)",
    ],
    "Oracle": [
        "function getPrice(address) view returns (uint256)",
        "function getPriceAgo(address,uint256) view returns (uint256)",
        "function flashCrash(address)",
        "function setPrice(address,uint256,string)",
    ],
    "Vault": [
        "function deposit(uint256) returns (uint256)",
        "function claimAll() returns (uint256)",
        "function executeAgentRebalance(address[],uint256[],bytes32,string)",
        "function nav() view returns (uint256)",
        "function currentAllocBps(address) view returns (uint256)",
        "function breakerBreached(address) view returns (bool)",
        "function lastRebalanceAt() view returns (uint256)",
        "function cooldownSeconds() view returns (uint256)",
        "function sharesOf(address) view returns (uint256)",
    ],
}


def load_env(path):
    env = {}
    with open(path) as f:
        for line in f:
            line = line.strip()
            if line and "=" in line:
                k, v = line.split("=", 1)
                env[k] = v
    return env


def keccak256_text(text: str) -> bytes:
    h = keccak.new(digest_bits=256)
    h.update(text.encode("utf-8"))
    return h.digest()


class Chain:
    def __init__(self):
        env = load_env(KEYS)
        self.pk = env["PRIVATE_KEY"]
        self.w3 = Web3(Web3.HTTPProvider(RPC))
        self.acct = self.w3.eth.account.from_key(self.pk)
        self.addr = self.acct.address
        dep = json.load(open(os.path.join(ROOT, "contracts/deployments.json")))
        self.c = {k: Web3.to_checksum_address(v) for k, v in dep["contracts"].items()}
        self.usdc = self._contract(self.c["tUSDC"], MIN_ABI["MockToken"])
        self.oracle = self._contract(self.c["ProgrammableStockOracle"], MIN_ABI["Oracle"])
        self.vault = self._contract(self.c["AgenticStockVault"], MIN_ABI["Vault"])
        self.tokens = [
            ("tNVDA", self.c["tNVDA"]), ("tAAPL", self.c["tAAPL"]),
            ("tTSLA", self.c["tTSLA"]), ("tSPY", self.c["tSPY"]),
        ]

    def _contract(self, address, human_abi):
        abi = []
        for entry in human_abi:
            kind, rest = entry.split(" ", 1)
            name = rest.split("(")[0]
            args = rest.split("(")[1].split(")")[0]
            inputs = []
            if args.strip():
                for i, t in enumerate(args.split(",")):
                    inputs.append({"name": f"a{i}", "type": t.strip()})
            outputs = []
            state = "nonpayable"
            if "view" in entry:
                state = "view"
                outputs = [{"name": "", "type": "uint256"}] if "uint256" in entry.split("returns")[-1] else (
                    [{"name": "", "type": "bool"}] if "bool" in entry.split("returns")[-1] else [])
            abi.append({"type": "function", "name": name, "inputs": inputs,
                        "outputs": outputs, "stateMutability": state})
        return self.w3.eth.contract(address=Web3.to_checksum_address(address), abi=abi)

    def send(self, fn, gas=900_000):
        """Broadcast a tx with explicit gas (no estimation) so that deliberate
        guardrail violations land on-chain as real reverted transactions."""
        tx = fn.build_transaction({
            "from": self.addr,
            "nonce": self.w3.eth.get_transaction_count(self.addr),
            "gas": gas,
            "gasPrice": int(self.w3.eth.gas_price * 1.2),
            "chainId": 84532,
        })
        signed = self.acct.sign_transaction(tx)
        h = self.w3.eth.send_raw_transaction(signed.raw_transaction)
        receipt = self.w3.eth.wait_for_transaction_receipt(h, timeout=180)
        return h.hex(), receipt.status  # 1 success, 0 reverted


def fmt_usd(e18):
    return e18 / 1e18


def compute_targets(chain: Chain):
    """Momentum + volatility-adjusted risk parity -> target bps per token."""
    lines = []
    raw = {}
    for sym, addr in chain.tokens:
        p_now = chain.oracle.functions.getPrice(addr).call()
        p_ago = chain.oracle.functions.getPriceAgo(addr, 3600).call()
        mom = (p_now - p_ago) / p_ago if p_ago else 0.0
        vol = max(abs(mom), 0.02)
        score = max(0.05, 0.30 + mom * 3.0) / vol
        raw[sym] = (p_now, mom, vol, score)
        lines.append(
            f"{sym}: price ${fmt_usd(p_now):.2f} (1h ago ${fmt_usd(p_ago):.2f}), "
            f"momentum {mom*100:+.2f}%, vol proxy {vol*100:.2f}%, score {score:.3f}"
        )
    total = sum(v[3] for v in raw.values())
    targets = {}
    for sym, (_, _, _, score) in raw.items():
        bps = int(round(score / total * 9000))  # 90% invested, 10% cash buffer
        targets[sym] = min(bps, 3800)  # stay inside the 40% on-chain cap
    return targets, lines


def rebalance(chain: Chain, targets, label, log_lines):
    addrs = [a for _, a in chain.tokens]
    bps = [targets[s] for s, _ in chain.tokens]
    reasoning = (
        f"BaseGuard Agent decision — {label}\n"
        f"Time (unix): {int(time.time())}\n"
        + "\n".join(log_lines)
        + f"\nTargets (bps): {targets}\n"
        f"Policy respected: each target <= 3800 bps (cap 4000), sum {sum(bps)} <= 10000.\n"
        f"Strategy: momentum + volatility-adjusted risk parity."
    )
    rh = keccak256_text(reasoning)
    fn = chain.vault.functions.executeAgentRebalance(addrs, bps, rh, label)
    txh, status = chain.send(fn)
    return txh, status, "0x" + rh.hex(), reasoning


def wait_cooldown(chain: Chain):
    last = chain.vault.functions.lastRebalanceAt().call()
    cd = chain.vault.functions.cooldownSeconds().call()
    if last == 0:
        return
    now = chain.w3.eth.get_block("latest")["timestamp"]
    wait = last + cd - now + 2
    if wait > 0:
        print(f"  waiting {wait}s for vault cooldown...")
        time.sleep(wait)
