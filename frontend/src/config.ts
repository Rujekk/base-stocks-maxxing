import type { Address } from 'viem';

/**
 * ─────────────────────────────────────────────────────────────────────────
 *  DEPLOY STEP: patch ONLY the `addresses` block below with the deployed
 *  Base Sepolia contract addresses, then rebuild (`npm run build`).
 *  Everything else in the app reads addresses from this single file.
 * ─────────────────────────────────────────────────────────────────────────
 */
export const ZERO_ADDRESS = '0x0000000000000000000000000000000000000000' as Address;

export interface TokenMeta {
  /** Key used across the UI / CONFIG.tokens */
  key: string;
  symbol: string;
  name: string;
  decimals: number;
  /** Fallback display price (USD) used before / without on-chain reads. */
  initialPrice: number;
  isQuote?: boolean;
}

export const CONFIG = {
  chainId: 84532,
  chainName: 'Base Sepolia',
  rpcUrl: 'https://sepolia.base.org',
  explorerUrl: 'https://sepolia.basescan.org',

  /** ⚠ PLACEHOLDERS — deploy step must patch every field in this block. */
  addresses: {
    /** MockToken — tUSDC (quote token, 6 decimals) */
    tUSDC: ZERO_ADDRESS as Address,
    /** MockToken — tNVDA (18 decimals) */
    tNVDA: ZERO_ADDRESS as Address,
    /** MockToken — tAAPL (18 decimals) */
    tAAPL: ZERO_ADDRESS as Address,
    /** MockToken — tTSLA (18 decimals) */
    tTSLA: ZERO_ADDRESS as Address,
    /** MockToken — tSPY (18 decimals) */
    tSPY: ZERO_ADDRESS as Address,
    /** ProgrammableStockOracle */
    oracle: ZERO_ADDRESS as Address,
    /** MockExchange */
    exchange: ZERO_ADDRESS as Address,
    /** AgenticStockVault */
    vault: ZERO_ADDRESS as Address,
  },

  tokens: [
    { key: 'tUSDC', symbol: 'tUSDC', name: 'Simulated USD Coin (quote)', decimals: 6, initialPrice: 1, isQuote: true },
    { key: 'tNVDA', symbol: 'tNVDA', name: 'Simulated NVIDIA', decimals: 18, initialPrice: 187.42 },
    { key: 'tAAPL', symbol: 'tAAPL', name: 'Simulated Apple', decimals: 18, initialPrice: 232.15 },
    { key: 'tTSLA', symbol: 'tTSLA', name: 'Simulated Tesla', decimals: 18, initialPrice: 342.74 },
    { key: 'tSPY', symbol: 'tSPY', name: 'Simulated S&P 500 ETF', decimals: 18, initialPrice: 598.31 },
  ] as TokenMeta[],
} as const;

/** Stock (non-quote) tokens, in display order. */
export const STOCK_TOKENS: TokenMeta[] = CONFIG.tokens.filter((t) => !t.isQuote);
export const QUOTE_TOKEN: TokenMeta = CONFIG.tokens[0];

export function tokenAddress(meta: TokenMeta): Address {
  return (CONFIG.addresses as Record<string, Address>)[meta.key] ?? ZERO_ADDRESS;
}

export function isConfigured(address: string): boolean {
  return !!address && address.toLowerCase() !== ZERO_ADDRESS;
}

/** True once the deploy step has patched in real addresses. */
export const CONTRACTS_CONFIGURED =
  isConfigured(CONFIG.addresses.oracle) && isConfigured(CONFIG.addresses.vault) && isConfigured(CONFIG.addresses.tUSDC);
