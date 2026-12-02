# BaseGuard Equity Agent

**A bounded AI equity agent whose risk limits live on-chain, not in a prompt.**

Built for the **Base Builder Quest — "Stocks Maxxing Season"** (Track 3: Programmable Stock Markets) on **Base Sepolia testnet (chainId 84532)**.

> ⚠️ **Disclaimer:** This is a non-custodial **testnet engineering prototype** for education and research. All tokens are simulated and have **no real monetary value**. Nothing here is a real security, an offer of securities, or investment advice. Testnet submissions are explicitly allowed by the Quest rules and are not judged less favorably.

## Live demo

**Terminal:** https://rujekk.github.io/base-stocks-maxxing/ — reads live Base Sepolia state, shows the Live Agent Decision Feed from the session below, and links every decision to Basescan.
**Demo video:** [`video/demo_stocks_maxxing.mp4`](video/demo_stocks_maxxing.mp4) (1080p, 97 s).

## The idea

AI trading agents are easy to prompt and hard to trust. BaseGuard flips the trust model:

- A human depositor sets **policy guardrails on-chain**: max single-stock allocation (40%), a stop-loss **circuit breaker** (−8% within 1 hour), and a rebalance **cooldown** (30 s demo setting).
- An off-chain agent (momentum + volatility-adjusted risk parity) proposes portfolio targets.
- The vault contract executes the proposal **only if every invariant holds** — otherwise the transaction **reverts**. The agent literally cannot break the rules; two deliberate violations are recorded on Basescan as reverted transactions.
- Every successful execution stores a `reasoningHash` = keccak256 of the agent's human-readable reasoning log, so each decision is auditable after the fact.

## Architecture

```
                        ┌────────────────────────────────────────────┐
                        │            AgenticStockVault               │
   Depositor ──deposit─▶│  tUSDC custody · shares · NAV              │
                        │  POLICY: maxAlloc 40% · stop-loss −8%/1h   │
                        │          cooldown · agent allowlist        │
                        └──────▲───────────────────────┬─────────────┘
              executeAgentRebalance│ (reverts on ANY     │ swaps at
                        │          │  guardrail breach)  ▼ oracle price
   ┌─────────────┐      │   ┌────────────────┐   ┌──────────────────┐
   │ Agent (py)  │──────┘   │ Reasoning log  │   │  MockExchange    │
   │ momentum +  │          │ keccak256 ────▶│   │  (zero-fee, real │
   │ risk parity │          │ stored on-chain│   │   token backing) │
   └─────────────┘          └────────────────┘   └────────▲─────────┘
                                                          │ prices +
   ┌──────────────────────────┐    scenario moves         │ history
   │ ProgrammableStockOracle  │───────────────────────────┘
   │ INIT / bullRun +15%      │
   │ flashCrash −12%          │   Simulated tokens (public faucet):
   │ earningsSpike +9%        │   tUSDC · tNVDA · tAAPL · tTSLA · tSPY
   └──────────────────────────┘
```

## Contracts (Base Sepolia)

| Contract | Address |
|---|---|
| tUSDC (MockToken) | [`0x908fc8e33009fe1f8577373e5a90d0535cfb2d8f`](https://sepolia.basescan.org/address/0x908fc8e33009fe1f8577373e5a90d0535cfb2d8f) |
| tNVDA (MockToken) | [`0xd16cf40ac674862aaea9c80c6a41a2fa861339b2`](https://sepolia.basescan.org/address/0xd16cf40ac674862aaea9c80c6a41a2fa861339b2) |
| tAAPL (MockToken) | [`0xea9b441b25ce84423b43f8b642c52491480ba270`](https://sepolia.basescan.org/address/0xea9b441b25ce84423b43f8b642c52491480ba270) |
| tTSLA (MockToken) | [`0x7608f6d0a348a97d0802b610bd9663a868f14f57`](https://sepolia.basescan.org/address/0x7608f6d0a348a97d0802b610bd9663a868f14f57) |
| tSPY (MockToken) | [`0xf3669abc8f8d9942643b1f37203d3c8e0957fb7c`](https://sepolia.basescan.org/address/0xf3669abc8f8d9942643b1f37203d3c8e0957fb7c) |
| ProgrammableStockOracle | [`0xd5f6a3c188f357e02a2c684a242a602e2caa5996`](https://sepolia.basescan.org/address/0xd5f6a3c188f357e02a2c684a242a602e2caa5996) |
| MockExchange | [`0xdbb9156388c6d62036fcc589d2522c067a41249b`](https://sepolia.basescan.org/address/0xdbb9156388c6d62036fcc589d2522c067a41249b) |
| AgenticStockVault | [`0x58c106b371566e75544f97f4ae812e19591db7ef`](https://sepolia.basescan.org/address/0x58c106b371566e75544f97f4ae812e19591db7ef) |

Machine-readable copy: [`contracts/deployments.json`](contracts/deployments.json) (written by the deploy script).

## Live agent session (proof)

A scripted live session ran 12 real Base Sepolia transactions — faucet claim, deposit, strategy rebalance, **two guardrail-blocked attempts recorded as on-chain reverted transactions**, a −12% flash crash with circuit-breaker activation, a de-risk exit, a full claim, and a final balanced portfolio left live for judges. Full machine-readable record: [`proofs/base_sepolia_txs.json`](proofs/base_sepolia_txs.json). Agent reasoning logs: [`agent/`](agent/).

| # | Step | Transaction | Status |
|---|---|---|---|
| 1 | tUSDC.faucet() — claim 10,000 simulated tUSDC | [`0x3a1809f2d3fa3e3c54…`](https://sepolia.basescan.org/tx/0x3a1809f2d3fa3e3c54e0d9a5bfa939fa740fcb202fd0ac9b4f3c37dfa04b27a3) | success |
| 2 | tUSDC.approve(vault, 2000) | [`0xbd112cc86d0b4a8ce1…`](https://sepolia.basescan.org/tx/0xbd112cc86d0b4a8ce18252fba976907e8e0044995336ae791580550542e7c9d8) | success |
| 3 | vault.deposit(1000 tUSDC) | [`0x1103bab2d9292eb020…`](https://sepolia.basescan.org/tx/0x1103bab2d9292eb020c01a4976852e2c99a2b3bb322487ec945f6b5f7d2ef802) | success |
| 4 | agent rebalance #1 (buy tNVDA/tAAPL/tTSLA/tSPY per strategy) | [`0xbacdd6b3d79d32cfb7…`](https://sepolia.basescan.org/tx/0xbacdd6b3d79d32cfb7157539ae20c6e5343f3a8929db60b3e78347afba88bf65) | success |
| 5 | BLOCKED attempt: rebalance with tNVDA 60% (> 40% cap) | [`0x243a1dfc4fe88879c0…`](https://sepolia.basescan.org/tx/0x243a1dfc4fe88879c003ec78418fc8276234d7b15460d01142d3dac6bd068e86) | reverted |
| 6 | oracle.flashCrash(tNVDA) — simulated -12% crash | [`0x7d6b403393e80e085c…`](https://sepolia.basescan.org/tx/0x7d6b403393e80e085cf25b037d5e63ab83ad4eb31bd08666fb786d8263693065) | success |
| 7 | BLOCKED attempt: increase tNVDA while circuit breaker breached | [`0xfed02a615498ce18be…`](https://sepolia.basescan.org/tx/0xfed02a615498ce18bee91b2a3b93b05f0ed96b363b48ad7146318707d988ecc3) | reverted |
| 8 | agent de-risk rebalance (tNVDA -> 0) | [`0x46df46d0ebd086fbd5…`](https://sepolia.basescan.org/tx/0x46df46d0ebd086fbd51d92912a56f439b3955bf6b51b0c0a275752c2cc46a480) | success |
| 9 | vault.claimAll() — withdraw all (realizes crash loss) | [`0x96fe320931e287c00f…`](https://sepolia.basescan.org/tx/0x96fe320931e287c00f6a58ac37d03cf294c9fe7bbbcfcb63f8746be20e2d3eb4) | success |
| 10 | vault.deposit(1000 tUSDC) — re-fund live demo vault | [`0x763249162bb599e102…`](https://sepolia.basescan.org/tx/0x763249162bb599e102aaaa75fabf1df4bfeb1af2f18c2afb8f68e311d29b1325) | success |
| 11 | oracle.setPrice(tNVDA, 187.42, RECOVERY) — scenario reset | [`0x2d27dd00c02c5d8c7c…`](https://sepolia.basescan.org/tx/0x2d27dd00c02c5d8c7c3ac3caf0cf1c4b668074a74facaed7f0f195344ab7b450) | success |
| 12 | agent final rebalance (balanced live portfolio) | [`0x71c537ebc4a23e6106…`](https://sepolia.basescan.org/tx/0x71c537ebc4a23e61067c4d85f8baffab57e2898e6994e7f549e4504e22a6801a) | success |


## Run it

```bash
# contracts + tests
cd contracts && ~/workspace/tools/foundry/forge test   # 20 tests

# deploy (needs a faucet-funded testnet deployer; key stays outside the repo)
agent/.venv/bin/python scripts/deploy.py

# live agent session
agent/.venv/bin/python scripts/simulate_market_session.py

# frontend
cd frontend && npm install && npm run dev
```

## Tests

20 Foundry unit tests cover: ERC-20 + faucet rate limits, oracle scenario math and price-history windows, exchange roundtrips, deposit/withdraw accounting, happy-path agent rebalance with reasoning event, and every guardrail revert — allocation cap, invalid targets, unsupported token, non-agent caller, zero-NAV, cooldown, and the circuit breaker (blocks increases, allows de-risking, ignores a −5% dip). Log: [`proofs/test_suite.log`](proofs/test_suite.log).

## Open-source disclosures

Built from scratch for this Quest with: Solidity 0.8.24 + Foundry (MIT/Apache-2.0), React + Vite + viem (MIT), Python + web3.py (MIT). No proprietary or paid services. All "stocks" are simulated testnet tokens created for this prototype.

## License

MIT — see repository. Entrant retains IP per Quest rules; public demo materials are shared for the sponsor's promotional use as described in the Official Rules.
