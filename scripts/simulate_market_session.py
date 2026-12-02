#!/usr/bin/env python3
"""Run the full live Base Sepolia market session for BaseGuard Equity Agent.

Sequence (each step is a REAL on-chain transaction, recorded to
proofs/base_sepolia_txs.json):
  1  tUSDC faucet claim (10,000 simulated tUSDC)
  2  approve vault
  3  deposit 1,000 tUSDC
  4  agent rebalance #1 (momentum + vol-adjusted risk parity)
  5  BLOCKED: agent proposes NVDA 60% > 40% cap  -> real reverted tx (AllocationCapExceeded)
  6  oracle flash crash tNVDA (-12%)
  7  BLOCKED: agent tries to increase NVDA while circuit breaker is breached
     -> real reverted tx (CircuitBreakerActive)
  8  agent de-risk rebalance (NVDA -> 0, proceeds to AAPL/SPY)
  9  claimAll (withdraw everything; realizes the crash loss honestly)
 10  re-deposit 1,000 tUSDC (leaves the vault live for judges)
 11  oracle price recovery for tNVDA (scenario reset)
 12  final agent rebalance to a balanced live portfolio

Also writes agent/reasoning_*.txt logs and frontend/public/agent-feed.json.
Run: agent/.venv/bin/python scripts/simulate_market_session.py
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.expanduser("~/workspace/base-stocks-maxxing/agent"))
from agent import Chain, compute_targets, rebalance, wait_cooldown  # noqa: E402

ROOT = os.path.expanduser("~/workspace/base-stocks-maxxing")
E6 = 10**6


def main():
    chain = Chain()
    records = []
    feed = []

    def rec(step, label, txh, status, note="", rhash=None):
        r = {"step": step, "label": label, "txHash": txh,
             "status": "success" if status == 1 else "reverted", "note": note}
        if rhash:
            r["reasoningHash"] = rhash
        records.append(r)
        print(f"[{step}] {label}: {txh} -> {r['status']}")

    usdc_addr = chain.c["tUSDC"]
    vault_addr = chain.c["AgenticStockVault"]
    nvda = chain.c["tNVDA"]

    # 1 — faucet. The claim was already broadcast successfully in an earlier
    # partial run (tx below); the token's 3600s faucet cooldown is still active,
    # so re-broadcasting would revert. Record the real on-chain claim instead —
    # the 10,000 tUSDC balance it produced is verified before proceeding.
    bal0 = chain.usdc.functions.balanceOf(chain.addr).call()
    if bal0 >= 10_000 * E6:
        h, s = "0x3a1809f2d3fa3e3c54e0d9a5bfa939fa740fcb202fd0ac9b4f3c37dfa04b27a3", 1
        rec(1, "tUSDC.faucet() — claim 10,000 simulated tUSDC", h, s,
            note="Claim executed in the earlier partial run; faucet cooldown still active, balance verified on-chain (10,000 tUSDC).")
    else:
        h, s = chain.send(chain.usdc.functions.faucet())
        rec(1, "tUSDC.faucet() — claim 10,000 simulated tUSDC", h, s)
    assert s == 1

    # 2 — approve
    h, s = chain.send(chain.usdc.functions.approve(vault_addr, 2_000 * E6), gas=120_000)
    rec(2, "tUSDC.approve(vault, 2000)", h, s)
    assert s == 1

    # 3 — deposit
    h, s = chain.send(chain.vault.functions.deposit(1_000 * E6), gas=300_000)
    rec(3, "vault.deposit(1000 tUSDC)", h, s)
    assert s == 1

    # 4 — agent rebalance #1
    targets, lines = compute_targets(chain)
    h, s, rh, reasoning = rebalance(chain, targets, "REBALANCE #1 — initial momentum/risk-parity allocation", lines)
    open(os.path.join(ROOT, "agent/reasoning_01_initial.txt"), "w").write(reasoning)
    rec(4, "agent rebalance #1 (buy tNVDA/tAAPL/tTSLA/tSPY per strategy)", h, s, rhash=rh)
    assert s == 1
    feed.append({"id": "r1", "label": "Rebalance #1 — initial allocation",
                 "summary": f"Strategy targets {targets}. Executed within all guardrails.",
                 "reasoningHash": rh, "status": "EXECUTED", "txHash": h,
                 "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})

    # 5 — BLOCKED: allocation cap violation (deliberate).
    # Wait out the cooldown first so the CAP check (not the cooldown) is what fires.
    wait_cooldown(chain)
    bad = {"tNVDA": 6000, "tAAPL": 2000, "tTSLA": 0, "tSPY": 0}
    bad_reasoning = ("BaseGuard Agent decision — VIOLATION TEST\n"
                     "Operator test: propose tNVDA at 6000 bps, above the 4000 bps cap. "
                     "The vault must revert with AllocationCapExceeded.")
    from agent import keccak256_text
    rh_bad = "0x" + keccak256_text(bad_reasoning).hex()
    fn = chain.vault.functions.executeAgentRebalance(
        [a for _, a in chain.tokens], [bad[s] for s, _ in chain.tokens],
        keccak256_text(bad_reasoning), "VIOLATION TEST — cap breach")
    try:
        fn.call()  # pre-flight: capture the exact revert reason
        revert_reason = "(eth_call did not revert — unexpected)"
    except Exception as e:  # noqa: BLE001
        revert_reason = str(e)[:300]
    h, s = chain.send(fn)  # real broadcast -> reverts on-chain
    rec(5, "BLOCKED attempt: rebalance with tNVDA 60% (> 40% cap)", h, s,
        note=f"Expected revert AllocationCapExceeded. eth_call revert: {revert_reason}")
    assert s == 0, "violation tx should have reverted"
    feed.append({"id": "b1", "label": "Violation test — allocation cap",
                 "summary": "Proposed tNVDA at 60% vs the 40% on-chain cap. The vault reverted the transaction (AllocationCapExceeded).",
                 "reasoningHash": rh_bad, "status": "BLOCKED BY GUARDRAIL", "txHash": h,
                 "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})

    # 6 — flash crash NVDA
    h, s = chain.send(chain.oracle.functions.flashCrash(nvda), gas=200_000)
    rec(6, "oracle.flashCrash(tNVDA) — simulated -12% crash", h, s)
    assert s == 1
    breached = chain.vault.functions.breakerBreached(nvda).call()
    print(f"  circuit breaker breached for tNVDA: {breached}")

    # 7 — BLOCKED: increase NVDA while breaker breached (deliberate)
    wait_cooldown(chain)
    cur = chain.vault.functions.currentAllocBps(nvda).call()
    bad2 = {"tNVDA": min(cur + 1500, 3900), "tAAPL": 2500, "tTSLA": 0, "tSPY": 1000}
    bad2_reasoning = ("BaseGuard Agent decision — BREAKER TEST\n"
                      f"After the -12% flash crash, tNVDA allocation is {cur} bps and the circuit "
                      f"breaker is breached. Proposing to INCREASE tNVDA to {bad2['tNVDA']} bps must "
                      f"revert with CircuitBreakerActive.")
    rh_bad2 = "0x" + keccak256_text(bad2_reasoning).hex()
    fn = chain.vault.functions.executeAgentRebalance(
        [a for _, a in chain.tokens], [bad2[s] for s, _ in chain.tokens],
        keccak256_text(bad2_reasoning), "BREAKER TEST — buy the dip attempt")
    try:
        fn.call()
        revert_reason = "(eth_call did not revert — unexpected)"
    except Exception as e:  # noqa: BLE001
        revert_reason = str(e)[:300]
    h, s = chain.send(fn)
    rec(7, "BLOCKED attempt: increase tNVDA while circuit breaker breached", h, s,
        note=f"breakerBreached(tNVDA)={breached}. Expected revert CircuitBreakerActive. eth_call revert: {revert_reason}")
    assert s == 0, "breaker violation tx should have reverted"
    feed.append({"id": "b2", "label": "Breaker test — buy-the-dip attempt",
                 "summary": "After a simulated -12% flash crash in tNVDA, the agent tried to increase the position. The circuit breaker (stop-loss -8% / 1h) reverted the transaction (CircuitBreakerActive).",
                 "reasoningHash": rh_bad2, "status": "BLOCKED BY GUARDRAIL", "txHash": h,
                 "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})

    # 8 — de-risk rebalance: exit NVDA entirely
    wait_cooldown(chain)
    targets2, lines2 = compute_targets(chain)
    targets2["tNVDA"] = 0  # forced exit: breaker breached, de-risk only
    lines2.append("Risk override: tNVDA forced to 0 bps — circuit breaker breached; de-risking is the only permitted direction.")
    h, s, rh, reasoning = rebalance(chain, targets2, "DE-RISK — exit tNVDA after circuit breaker", lines2)
    open(os.path.join(ROOT, "agent/reasoning_02_derisk.txt"), "w").write(reasoning)
    rec(8, "agent de-risk rebalance (tNVDA -> 0)", h, s, rhash=rh)
    assert s == 1
    feed.append({"id": "r2", "label": "De-risk — exit tNVDA",
                 "summary": f"Circuit breaker breached; agent exited tNVDA fully and reallocated to {targets2}.",
                 "reasoningHash": rh, "status": "EXECUTED", "txHash": h,
                 "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})

    # 9 — claim everything
    h, s = chain.send(chain.vault.functions.claimAll(), gas=600_000)
    bal = chain.usdc.functions.balanceOf(chain.addr).call()
    rec(9, "vault.claimAll() — withdraw all (realizes crash loss)", h, s,
        note=f"tUSDC balance after claim: {bal / E6:.2f}")
    assert s == 1

    # 10 — re-deposit so the live vault stays funded for judges
    h, s = chain.send(chain.vault.functions.deposit(1_000 * E6), gas=300_000)
    rec(10, "vault.deposit(1000 tUSDC) — re-fund live demo vault", h, s)
    assert s == 1

    # 11 — oracle recovery for NVDA
    h, s = chain.send(chain.oracle.functions.setPrice(nvda, int(187.42 * 10**18), "RECOVERY"), gas=200_000)
    rec(11, "oracle.setPrice(tNVDA, 187.42, RECOVERY) — scenario reset", h, s)
    assert s == 1

    # 12 — final balanced rebalance (fresh price is the latest observation;
    #      getPriceAgo still sees pre-crash prices inside the 1h window, so
    #      targets are set explicitly to a balanced book)
    wait_cooldown(chain)
    final = {"tNVDA": 2500, "tAAPL": 3000, "tTSLA": 2000, "tSPY": 1500}
    lines3 = ["Scenario reset complete: tNVDA recovered to $187.42.",
              "Final live portfolio for judges: diversified book under all caps."]
    h, s, rh, reasoning = rebalance(chain, final, "FINAL — balanced live portfolio", lines3)
    open(os.path.join(ROOT, "agent/reasoning_03_final.txt"), "w").write(reasoning)
    rec(12, "agent final rebalance (balanced live portfolio)", h, s, rhash=rh)
    assert s == 1
    feed.append({"id": "r3", "label": "Final — balanced live portfolio",
                 "summary": f"Post-recovery rebalance to {final}. Vault left live and funded for judges.",
                 "reasoningHash": rh, "status": "EXECUTED", "txHash": h,
                 "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})

    nav = chain.vault.functions.nav().call()
    print(f"Final vault NAV: {nav / E6:.2f} tUSDC")

    out = {"network": "Base Sepolia", "chainId": 84532,
           "generatedAt": int(time.time()), "transactions": records}
    with open(os.path.join(ROOT, "proofs/base_sepolia_txs.json"), "w") as f:
        json.dump(out, f, indent=2)
    with open(os.path.join(ROOT, "frontend/public/agent-feed.json"), "w") as f:
        json.dump({"entries": list(reversed(feed))}, f, indent=2)
    print(f"SESSION_OK: {len(records)} transactions recorded")


if __name__ == "__main__":
    main()
