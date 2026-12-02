import { createPublicClient, createWalletClient, custom, http, defineChain, type Address, type WalletClient } from 'viem';
import { CONFIG } from './config';

export const baseSepoliaChain = defineChain({
  id: CONFIG.chainId,
  name: CONFIG.chainName,
  nativeCurrency: { name: 'Sepolia Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [CONFIG.rpcUrl] } },
  blockExplorers: { default: { name: 'BaseScan (Sepolia)', url: CONFIG.explorerUrl } },
  testnet: true,
});

export const publicClient = createPublicClient({
  chain: baseSepoliaChain,
  transport: http(CONFIG.rpcUrl),
});

declare global {
  interface Window {
    ethereum?: unknown;
  }
}

export function hasInjectedWallet(): boolean {
  return typeof window !== 'undefined' && !!window.ethereum;
}

/** Ask the injected wallet to switch to (or add) Base Sepolia. */
export async function ensureBaseSepolia(): Promise<void> {
  if (!window.ethereum) throw new Error('No injected wallet (window.ethereum) found.');
  const eth = window.ethereum as { request: (a: { method: string; params?: unknown }) => Promise<unknown> };
  try {
    await eth.request({ method: 'wallet_switchEthereumChain', params: [{ chainId: '0x' + CONFIG.chainId.toString(16) }] });
  } catch {
    await eth.request({
      method: 'wallet_addEthereumChain',
      params: [{
        chainId: '0x' + CONFIG.chainId.toString(16),
        chainName: CONFIG.chainName,
        nativeCurrency: { name: 'Sepolia Ether', symbol: 'ETH', decimals: 18 },
        rpcUrls: [CONFIG.rpcUrl],
        blockExplorerUrls: [CONFIG.explorerUrl],
      }],
    });
  }
}

export async function connectWallet(): Promise<{ address: Address; client: WalletClient }> {
  if (!window.ethereum) throw new Error('No injected wallet found. Install a wallet extension, or use the read-only panels.');
  await ensureBaseSepolia();
  const client = createWalletClient({ chain: baseSepoliaChain, transport: custom(window.ethereum as never) });
  const [address] = await client.requestAddresses();
  return { address, client };
}

export function getWalletClient(): WalletClient {
  if (!window.ethereum) throw new Error('No injected wallet (window.ethereum) found.');
  return createWalletClient({ chain: baseSepoliaChain, transport: custom(window.ethereum as never) });
}

// ── Formatting helpers (monospace numerals in the UI) ─────────────────────
export const fmtUsd = (n: number, dp = 2) =>
  n.toLocaleString('en-US', { minimumFractionDigits: dp, maximumFractionDigits: dp });
export const fmtPctFromBps = (bps: bigint | number) => `${(Number(bps) / 100).toFixed(2)}%`;
/** tUSDC amounts are 6-decimal base units → human USD number. */
export const usdcUnitsToNumber = (v: bigint) => Number(v) / 1e6;
/** Oracle prices are 1e18-scaled → human USD number. */
export const price1e18ToNumber = (v: bigint) => Number(v) / 1e18;
export const shortAddr = (a: string) => (a.length > 12 ? `${a.slice(0, 6)}…${a.slice(-4)}` : a);
export const errMsg = (e: unknown) => (e instanceof Error ? e.message.split('\n')[0] : String(e));
