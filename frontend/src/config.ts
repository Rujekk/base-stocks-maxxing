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

  /** Deployed on Base Sepolia — see contracts/deployments.json. */
  addresses: {
    /** MockToken — tUSDC (quote token, 6 decimals) */
    tUSDC: '0x908fC8E33009fe1F8577373e5a90d0535Cfb2d8F' as Address,
    /** MockToken — tNVDA (18 decimals) */
    tNVDA: '0xD16cF40ac674862AaeA9C80c6A41A2Fa861339B2' as Address,
    /** MockToken — tAAPL (18 decimals) */
    tAAPL: '0xea9b441B25ce84423B43f8B642c52491480ba270' as Address,
    /** MockToken — tTSLA (18 decimals) */
    tTSLA: '0x7608f6d0A348A97d0802b610BD9663A868f14F57' as Address,
    /** MockToken — tSPY (18 decimals) */
    tSPY: '0xF3669abC8F8d9942643B1F37203d3C8E0957fb7C' as Address,
    /** ProgrammableStockOracle */
    oracle: '0xd5f6a3C188F357E02A2C684a242a602e2caA5996' as Address,
    /** MockExchange */
    exchange: '0xdbb9156388c6D62036fcC589d2522C067A41249b' as Address,
    /** AgenticStockVault */
    vault: '0x58C106B371566E75544f97f4AE812E19591DB7ef' as Address,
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
