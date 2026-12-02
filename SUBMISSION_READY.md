# SUBMISSION_READY — BaseGuard Equity Agent
### Base Builder Quest "Stocks Maxxing Season" — submission closes **Dec 12, 2026, 11:59 PM UTC**

> **STATUS (2026-12-02, updated post-deployment):** ✅ **FULLY DEPLOYED AND LIVE.** 8 contracts on Base Sepolia (code verified on-chain), a 12-transaction live agent session completed — including both guardrail-blocked attempts recorded as reverted on-chain transactions — frontend LIVE on GitHub Pages with the real addresses and decision feed, and the 1080p demo video rendered (`video/demo_stocks_maxxing.mp4`, 97 s). **The X post below is a DRAFT — not posted. The official form is NOT submitted.**

---

## FACTS — verified from https://www.base.org/stocksmaxxing (read 2026-12-02)

| Track | Prize pool | Partners |
|---|---|---|
| Track 1 — Meme and Community Economies | $61,000 | 9 partners |
| Track 2 — Agentic Stock Finance | $21,000 | 3 partners |
| Track 3 — Programmable Stock Markets | $23,000 | 4 partners |

- Total advertised: **$100,000+** = $50,000 Base-track prizes + $48,000 partner prizes + $6,000 community-voted build-in-public award (per the page FAQ).
- **No per-place (1st/2nd/3rd) breakdown is published on the Quest page.**
- Entry = public X post with a demo video (Loom or attached) tagging **@buildonbase** + the official submission form, by **Dec 12, 2026 11:59 PM UTC**.
- No purchase/funding/token-holding required. Testnet deployments are explicitly allowed and "will not be judged less favorably." Projects enabling trading for US users are not eligible (this project is a simulated testnet prototype — compliant).
- One submission per track; a project may win in only one track. Prizes paid in USDC on Base; KYC/W-8 only at payout.

## TRACK LOCK: **Track 3 — Programmable Stock Markets**

Reasoning: (1) larger pool ($23,000 vs $21,000) **and** more partner prize shots (4 vs 3); (2) exact product fit — Track 3's own description covers custom portfolios/indexes and programmable market infrastructure, which is literally what the vault is; (3) Track 2's "AI trading agent" narrative is the most crowded field in this Quest, while BaseGuard's differentiator is the programmable guardrail infrastructure itself.

---

## X POST DRAFT (copy-paste; attach `video/demo_stocks_maxxing.mp4`) — **NOT POSTED**

```
BaseGuard Equity Agent 🤖📈 — an AI stock agent on Base Sepolia whose risk limits live ON-CHAIN, not in a prompt:
• 40% allocation cap
• −8% circuit breaker
• rebalance cooldown
It tried breaking them twice — both trades REVERTED on-chain. 🛡️

Demo: https://rujekk.github.io/base-stocks-maxxing/
Code: https://github.com/Rujekk/base-stocks-maxxing
@buildonbase #StocksMaxxing

Simulated testnet prototype — not securities, not investment advice.
```

## OFFICIAL FORM — prepared answers (form NOT submitted)

- **Project name:** BaseGuard Equity Agent
- **Track:** Track 3 — Programmable Stock Markets
- **One-liner:** A bounded AI equity agent whose risk guardrails are enforced by a Base Sepolia smart contract — violations revert on-chain.
- **Description:** Users deposit simulated tUSDC into the AgenticStockVault and set on-chain policy (40% max single-stock allocation, −8%/1h circuit breaker, rebalance cooldown). An off-chain agent (momentum + volatility-adjusted risk parity) proposes rebalances; the vault executes only if every invariant holds, and anchors each decision with a keccak256 reasoningHash. A live session demonstrates two agent violations reverted on-chain (allocation cap; buying into a breached circuit breaker after a −12% flash crash), a de-risk exit, and a full claim. Frontend "Base Stocks Maxxing Terminal" reads live Base Sepolia state.
- **Live demo:** https://rujekk.github.io/base-stocks-maxxing/
- **GitHub:** https://github.com/Rujekk/base-stocks-maxxing
- **Demo video:** attach `video/demo_stocks_maxxing.mp4` to the X post (also in repo `video/`)
- **X post URL:** _(fill after posting)_
- **Builder:** Jamaludin (solo) — GitHub @Rujekk, X @Rujekkkk, Telegram @ForbinN, email syngnaniii@gmail.com
- **Prize payout wallet (EVM, per builder's standing instruction):** 0x9be63B7D664261A4D8c8aDa8442d76794be5659e
- **Contract addresses (Base Sepolia, chainId 84532):**
  - tUSDC: `0x908fc8e33009fe1f8577373e5a90d0535cfb2d8f` — https://sepolia.basescan.org/address/0x908fc8e33009fe1f8577373e5a90d0535cfb2d8f
  - tNVDA: `0xd16cf40ac674862aaea9c80c6a41a2fa861339b2` — https://sepolia.basescan.org/address/0xd16cf40ac674862aaea9c80c6a41a2fa861339b2
  - tAAPL: `0xea9b441b25ce84423b43f8b642c52491480ba270` — https://sepolia.basescan.org/address/0xea9b441b25ce84423b43f8b642c52491480ba270
  - tTSLA: `0x7608f6d0a348a97d0802b610bd9663a868f14f57` — https://sepolia.basescan.org/address/0x7608f6d0a348a97d0802b610bd9663a868f14f57
  - tSPY: `0xf3669abc8f8d9942643b1f37203d3c8e0957fb7c` — https://sepolia.basescan.org/address/0xf3669abc8f8d9942643b1f37203d3c8e0957fb7c
  - ProgrammableStockOracle: `0xd5f6a3c188f357e02a2c684a242a602e2caa5996` — https://sepolia.basescan.org/address/0xd5f6a3c188f357e02a2c684a242a602e2caa5996
  - MockExchange: `0xdbb9156388c6d62036fcc589d2522c067a41249b` — https://sepolia.basescan.org/address/0xdbb9156388c6d62036fcc589d2522c067a41249b
  - AgenticStockVault: `0x58c106b371566e75544f97f4ae812e19591db7ef` — https://sepolia.basescan.org/address/0x58c106b371566e75544f97f4ae812e19591db7ef


- **Live session transactions (12, Base Sepolia):**
  - Step 1 — tUSDC.faucet() — claim 10,000 simulated tUSDC: https://sepolia.basescan.org/tx/0x3a1809f2d3fa3e3c54e0d9a5bfa939fa740fcb202fd0ac9b4f3c37dfa04b27a3 (success)
  - Step 2 — tUSDC.approve(vault, 2000): https://sepolia.basescan.org/tx/0xbd112cc86d0b4a8ce18252fba976907e8e0044995336ae791580550542e7c9d8 (success)
  - Step 3 — vault.deposit(1000 tUSDC): https://sepolia.basescan.org/tx/0x1103bab2d9292eb020c01a4976852e2c99a2b3bb322487ec945f6b5f7d2ef802 (success)
  - Step 4 — agent rebalance #1 (buy tNVDA/tAAPL/tTSLA/tSPY per strategy): https://sepolia.basescan.org/tx/0xbacdd6b3d79d32cfb7157539ae20c6e5343f3a8929db60b3e78347afba88bf65 (success)
  - Step 5 — BLOCKED attempt: rebalance with tNVDA 60% (> 40% cap): https://sepolia.basescan.org/tx/0x243a1dfc4fe88879c003ec78418fc8276234d7b15460d01142d3dac6bd068e86 (reverted)
  - Step 6 — oracle.flashCrash(tNVDA) — simulated -12% crash: https://sepolia.basescan.org/tx/0x7d6b403393e80e085cf25b037d5e63ab83ad4eb31bd08666fb786d8263693065 (success)
  - Step 7 — BLOCKED attempt: increase tNVDA while circuit breaker breached: https://sepolia.basescan.org/tx/0xfed02a615498ce18bee91b2a3b93b05f0ed96b363b48ad7146318707d988ecc3 (reverted)
  - Step 8 — agent de-risk rebalance (tNVDA -> 0): https://sepolia.basescan.org/tx/0x46df46d0ebd086fbd51d92912a56f439b3955bf6b51b0c0a275752c2cc46a480 (success)
  - Step 9 — vault.claimAll() — withdraw all (realizes crash loss): https://sepolia.basescan.org/tx/0x96fe320931e287c00f6a58ac37d03cf294c9fe7bbbcfcb63f8746be20e2d3eb4 (success)
  - Step 10 — vault.deposit(1000 tUSDC) — re-fund live demo vault: https://sepolia.basescan.org/tx/0x763249162bb599e102aaaa75fabf1df4bfeb1af2f18c2afb8f68e311d29b1325 (success)
  - Step 11 — oracle.setPrice(tNVDA, 187.42, RECOVERY) — scenario reset: https://sepolia.basescan.org/tx/0x2d27dd00c02c5d8c7c3ac3caf0cf1c4b668074a74facaed7f0f195344ab7b450 (success)
  - Step 12 — agent final rebalance (balanced live portfolio): https://sepolia.basescan.org/tx/0x71c537ebc4a23e61067c4d85f8baffab57e2898e6994e7f549e4504e22a6801a (success)
  - Blocked attempt #1 (step 5) evidenced by receipt status 0 + execution trace ending in `Revert AllocationCapExceeded(tNVDA, targetBps 6000, capBps 4000)`.
  - Blocked attempt #2 (step 7) evidenced by receipt status 0 + execution trace ending in custom error 0xdf74e893 = `CircuitBreakerActive(tNVDA, currentBps 2034, targetBps 3534)`, with `breakerBreached(tNVDA)=true` read on-chain after the −12% flash crash (step 6).

## Faucet funding — RESOLVED (2026-12-02)

The faucet blocker from the build phase was resolved when the deployer `0x6Ae734e0E367994b5f1c2418046867DB29d93759` was funded with 0.01 Base Sepolia ETH (funding tx `0xdae1c8dffaa20ce1c47044388b092cec871b187864e1a538dcc6cfd72097438d`, status success). Deployment (15 txs) and the 12-step live session then ran unattended from the prepared scripts; total gas spent across deployment + session ≈ 0.0002 ETH. Historical note: during the build phase every programmatic faucet route (pk910, Chainlink, QuickNode, Alchemy, Coinbase CDP, Superchain, L2Faucet) was captcha/login/mainnet-balance gated for automation; the funding ultimately arrived via a manual claim.

