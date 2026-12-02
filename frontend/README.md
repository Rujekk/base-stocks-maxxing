# BaseGuard Equity Agent — Frontend

"Base Stocks Maxxing Terminal": a dark financial-terminal SPA (React + Vite + TypeScript + viem)
for the BaseGuard Equity Agent prototype on **Base Sepolia** (chainId 84532).

## Build

```bash
npm install
npm run build   # tsc -b && vite build → dist/
npm run dev     # local dev server
```

Vite `base` is `'./'`, so `dist/` works under a GitHub Pages subpath.

## Deploy step — patch addresses first

Contract addresses live in **one file only**: `src/config.ts`, in `CONFIG.addresses`.
Replace every placeholder zero address, then rebuild:

| Field (`CONFIG.addresses.*`) | Contract |
|---|---|
| `tUSDC` | MockToken — tUSDC (6 decimals) |
| `tNVDA` | MockToken — tNVDA (18 decimals) |
| `tAAPL` | MockToken — tAAPL (18 decimals) |
| `tTSLA` | MockToken — tTSLA (18 decimals) |
| `tSPY` | MockToken — tSPY (18 decimals) |
| `oracle` | ProgrammableStockOracle |
| `exchange` | MockExchange |
| `vault` | AgenticStockVault |

Until patched, the app runs in a graceful placeholder mode: initial display prices
(NVDA 187.42, AAPL 232.15, TSLA 342.74, SPY 598.31), live block number, and the sample agent feed.

## Agent feed

The app fetches `./agent-feed.json` at runtime (served from `public/agent-feed.json`).
The agent/runner overwrites that file with real entries — no rebuild needed.
Schema: see the sample file; top level is `{ "entries": [ … ] }` (a bare array is also accepted).

## Disclaimer

Testnet engineering prototype. All tokens (tUSDC, tNVDA, tAAPL, tTSLA, tSPY) are simulated
ERC-20s on Base Sepolia with no monetary value. Nothing here is a security, an investment
offer, or financial advice.
