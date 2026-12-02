# BaseGuard Equity Agent

**A bounded AI equity agent whose risk limits live on-chain, not in a prompt.**

Built for the **Base Builder Quest — "Stocks Maxxing Season"** (Track 3: Programmable Stock Markets) on **Base Sepolia testnet (chainId 84532)**.

> ⚠️ **Disclaimer:** This is a non-custodial **testnet engineering prototype** for education and research. All tokens are simulated and have **no real monetary value**. Nothing here is a real security, an offer of securities, or investment advice. Testnet submissions are explicitly allowed by the Quest rules and are not judged less favorably.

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
| tUSDC (MockToken) | _pending deployment_ |
| tNVDA (MockToken) | _pending deployment_ |
| tAAPL (MockToken) | _pending deployment_ |
| tTSLA (MockToken) | _pending deployment_ |
| tSPY (MockToken) | _pending deployment_ |
| ProgrammableStockOracle | _pending deployment_ |
| MockExchange | _pending deployment_ |
| AgenticStockVault | _pending deployment_ |

Machine-readable copy: [`contracts/deployments.json`](contracts/deployments.json) (written by the deploy script).

## Live agent session (proof)

A scripted live session ran 12 real Base Sepolia transactions — faucet claim, deposit, strategy rebalance, **two guardrail-blocked attempts recorded as on-chain reverted transactions**, a −12% flash crash with circuit-breaker activation, a de-risk exit, a full claim, and a final balanced portfolio left live for judges. Full table: [`proofs/base_sepolia_txs.json`](proofs/base_sepolia_txs.json). Agent reasoning logs: [`agent/`](agent/).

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
