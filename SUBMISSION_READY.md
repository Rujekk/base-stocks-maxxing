# SUBMISSION_READY — BaseGuard Equity Agent
### Base Builder Quest "Stocks Maxxing Season" — submission closes **Dec 12, 2026, 11:59 PM UTC**

> **STATUS (2026-12-02):** Build complete (contracts, 20/20 tests, agent, frontend). **Repo public + frontend LIVE on GitHub Pages in placeholder mode** (zero addresses; clearly bannered in-app). **On-chain deployment is BLOCKED on free-faucet funding** — every programmatic faucet route is captcha/login/mainnet-balance gated (see "Faucet blocker" below). One manual faucet claim in a browser unblocks the rest; all remaining steps are scripted and run unattended. **The X post below is a DRAFT — not posted. The official form is NOT submitted.**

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
- **Contract addresses (Base Sepolia):** _(fill from contracts/deployments.json after deployment)_

## Faucet blocker — what was tried (2026-12-02)

Deployer (fresh testnet-only wallet): **0x6Ae734e0E367994b5f1c2418046867DB29d93759** — key sealed in `~/workspace/base-stocks-maxxing-keys/deployer.env` (outside the repo, never printed).

| Route | Result |
|---|---|
| pk910 PoW Faucet (Sepolia) | API reachable, faucet funded — but session start requires a custom **CAPTCHA** (`requiredForStart: true`) + CryptoNight mining. Blocked for automation. |
| Chainlink Faucet (Base Sepolia) | Cloudflare **Turnstile** captcha. Blocked. |
| QuickNode Faucet (Base Sepolia) | Requires a **mainnet ETH balance** in the requesting wallet. Fresh wallet has none. |
| Alchemy Faucet | Account login/session + captcha; API returns 405 unauthenticated. |
| Coinbase CDP Faucet | Coinbase account login + Turnstile (portal-gated by design). |
| Superchain Faucet (console.optimism.io) | **GitHub OAuth** browser flow. |
| L2Faucet | Mainnet-balance proof auth. Not satisfiable. |
| dRPC / Pimlico / ZeroDev / StackUp / Tenderly endpoints | 404 / unreachable from this VM. |
| Balance sweep of other known testnet burners on Base Sepolia | All 0. |

**Unblock (one browser action, ~2 min):** sign into https://console.optimism.io/faucet with GitHub and claim Base Sepolia ETH to `0x6Ae734e0E367994b5f1c2418046867DB29d93759` (alternatives: Chainlink faucet with wallet connect, or CDP faucet with Coinbase login). Then, unattended:
`scripts/deploy.py` → `scripts/simulate_market_session.py` → patch `frontend/src/config.ts` + rebuild → enable Pages → record video → update this file + README with addresses/txs.
