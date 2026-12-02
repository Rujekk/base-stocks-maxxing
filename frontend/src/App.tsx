import { useCallback, useEffect, useState } from 'react';
import { parseUnits, type Address } from 'viem';
import { CONFIG, CONTRACTS_CONFIGURED, STOCK_TOKENS, QUOTE_TOKEN, tokenAddress, isConfigured, type TokenMeta } from './config';
import { mockTokenAbi, oracleAbi, vaultAbi } from './abis';
import {
  publicClient, hasInjectedWallet, connectWallet, getWalletClient, ensureBaseSepolia,
  fmtUsd, fmtPctFromBps, usdcUnitsToNumber, price1e18ToNumber, shortAddr, errMsg,
} from './lib';

interface FeedEntry {
  id?: string;
  label: string;
  summary: string;
  reasoningHash: string;
  status: 'EXECUTED' | 'BLOCKED BY GUARDRAIL' | string;
  txHash?: string;
  timestamp?: string;
  token?: string;
}
interface PortfolioState {
  nav: bigint; cash: bigint; maxAllocBps: bigint; stopLossBps: bigint; cooldownSeconds: bigint;
  allocBps: Record<string, bigint>; breached: Record<string, boolean>;
}

const ZERO_HASH = '0x' + '0'.repeat(64);

export default function App() {
  const [block, setBlock] = useState<bigint | null>(null);
  const [prices, setPrices] = useState<Record<string, number>>(
    Object.fromEntries(STOCK_TOKENS.map((t) => [t.key, t.initialPrice])),
  );
  const [priceSource, setPriceSource] = useState<'oracle' | 'initial'>('initial');
  const [portfolio, setPortfolio] = useState<PortfolioState | null>(null);
  const [wallet, setWallet] = useState<Address | null>(null);
  const [feed, setFeed] = useState<FeedEntry[]>([]);
  const [feedError, setFeedError] = useState('');
  const [msg, setMsg] = useState<{ kind: 'ok' | 'error'; text: string } | null>(null);
  const [busy, setBusy] = useState('');
  const [depositAmt, setDepositAmt] = useState('100');
  const [scenarioToken, setScenarioToken] = useState<TokenMeta>(STOCK_TOKENS[0]);

  const flash = (kind: 'ok' | 'error', text: string) => setMsg({ kind, text });

  // ── Live block number ──────────────────────────────────────────────────
  useEffect(() => {
    let alive = true;
    const tick = async () => {
      try { const b = await publicClient.getBlockNumber(); if (alive) setBlock(b); } catch { /* RPC hiccup: keep last */ }
    };
    tick();
    const id = setInterval(tick, 5000);
    return () => { alive = false; clearInterval(id); };
  }, []);

  // ── Oracle prices + vault portfolio ────────────────────────────────────
  const refreshOnChain = useCallback(async () => {
    if (!CONTRACTS_CONFIGURED) return;
    try {
      const next: Record<string, number> = {};
      for (const t of STOCK_TOKENS) {
        const p = await publicClient.readContract({
          address: CONFIG.addresses.oracle, abi: oracleAbi, functionName: 'getPrice', args: [tokenAddress(t)],
        });
        next[t.key] = price1e18ToNumber(p as bigint);
      }
      setPrices(next); setPriceSource('oracle');
    } catch { setPriceSource('initial'); }

    try {
      const vault = CONFIG.addresses.vault;
      const [nav, cash, maxAllocBps, stopLossBps, cooldownSeconds] = await Promise.all([
        publicClient.readContract({ address: vault, abi: vaultAbi, functionName: 'nav' }),
        publicClient.readContract({ address: CONFIG.addresses.tUSDC, abi: mockTokenAbi, functionName: 'balanceOf', args: [vault] }),
        publicClient.readContract({ address: vault, abi: vaultAbi, functionName: 'maxAllocBps' }),
        publicClient.readContract({ address: vault, abi: vaultAbi, functionName: 'stopLossBps' }),
        publicClient.readContract({ address: vault, abi: vaultAbi, functionName: 'cooldownSeconds' }),
      ]) as [bigint, bigint, bigint, bigint, bigint];
      const allocBps: Record<string, bigint> = {};
      const breached: Record<string, boolean> = {};
      for (const t of STOCK_TOKENS) {
        allocBps[t.key] = await publicClient.readContract({ address: vault, abi: vaultAbi, functionName: 'currentAllocBps', args: [tokenAddress(t)] }) as bigint;
        breached[t.key] = await publicClient.readContract({ address: vault, abi: vaultAbi, functionName: 'breakerBreached', args: [tokenAddress(t)] }) as boolean;
      }
      setPortfolio({ nav, cash, maxAllocBps, stopLossBps, cooldownSeconds, allocBps, breached });
    } catch { setPortfolio(null); }
  }, []);

  useEffect(() => {
    refreshOnChain();
    const id = setInterval(refreshOnChain, 15000);
    return () => clearInterval(id);
  }, [refreshOnChain]);

  // ── Agent decision feed ────────────────────────────────────────────────
  useEffect(() => {
    fetch('./agent-feed.json')
      .then((r) => { if (!r.ok) throw new Error(`agent-feed.json: HTTP ${r.status}`); return r.json(); })
      .then((j) => setFeed(Array.isArray(j) ? j : (j.entries ?? [])))
      .catch((e) => setFeedError(errMsg(e)));
  }, []);

  // ── Wallet actions ─────────────────────────────────────────────────────
  const doConnect = async () => {
    try { const { address } = await connectWallet(); setWallet(address); flash('ok', `Wallet connected: ${address}`); }
    catch (e) { flash('error', errMsg(e)); }
  };

  const writeTx = async (label: string, fn: (client: ReturnType<typeof getWalletClient>, account: Address) => Promise<`0x${string}`>) => {
    if (!wallet) { flash('error', 'Connect a wallet first.'); return; }
    setBusy(label);
    try {
      await ensureBaseSepolia();
      const hash = await fn(getWalletClient(), wallet);
      flash('ok', `${label} submitted: ${hash}`);
      await publicClient.waitForTransactionReceipt({ hash }).catch(() => undefined);
      refreshOnChain();
    } catch (e) { flash('error', `${label} failed: ${errMsg(e)}`); }
    finally { setBusy(''); }
  };

  const doFaucet = (t: TokenMeta) => {
    if (!hasInjectedWallet()) { flash('error', `No wallet detected. Send a faucet request manually to ${t.symbol} at ${tokenAddress(t)} (MockToken.faucet()).`); return; }
    if (!wallet) { doConnect(); return; }
    writeTx(`Faucet ${t.symbol}`, (client, account) =>
      client.writeContract({ chain: undefined, account, address: tokenAddress(t), abi: mockTokenAbi, functionName: 'faucet', args: [] }));
  };

  const doDeposit = () => {
    const amount = parseUnits(depositAmt || '0', QUOTE_TOKEN.decimals);
    if (amount <= 0n) { flash('error', 'Enter a deposit amount greater than zero.'); return; }
    writeTx('Deposit tUSDC', async (client, account) => {
      const approveHash = await client.writeContract({ chain: undefined, account, address: CONFIG.addresses.tUSDC, abi: mockTokenAbi, functionName: 'approve', args: [CONFIG.addresses.vault, amount] });
      await publicClient.waitForTransactionReceipt({ hash: approveHash });
      return client.writeContract({ chain: undefined, account, address: CONFIG.addresses.vault, abi: vaultAbi, functionName: 'deposit', args: [amount] });
    });
  };

  const doScenario = (fnName: 'bullRun' | 'flashCrash' | 'earningsSpike', label: string) => {
    if (!wallet) { flash('error', 'Scenario controls are owner-only on-chain and need the demo owner wallet connected. Connect the oracle owner wallet to run a scenario.'); return; }
    writeTx(label, (client, account) =>
      client.writeContract({ chain: undefined, account, address: CONFIG.addresses.oracle, abi: oracleAbi, functionName: fnName, args: [tokenAddress(scenarioToken)] }));
  };

  const invested = portfolio ? portfolio.nav - portfolio.cash : 0n;
  const capPct = portfolio ? Number(portfolio.maxAllocBps) / 100 : 40;

  return (
    <div className="wrap">
      <header className="top">
        <div>
          <h1>BaseGuard <span>Equity Agent</span></h1>
          <div className="muted">Base Stocks Maxxing Terminal · Agentic Stock Vault with on-chain guardrails</div>
        </div>
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', alignItems: 'center' }}>
          <span className="badge">{CONFIG.chainName} · chainId {CONFIG.chainId}</span>
          <span className="badge">Block <span className="num">{block !== null ? block.toString() : '…'}</span></span>
          {wallet
            ? <span className="badge">{shortAddr(wallet)}</span>
            : <button className="btn primary" onClick={doConnect} disabled={!hasInjectedWallet()}>{hasInjectedWallet() ? 'Connect Wallet' : 'No wallet detected'}</button>}
        </div>
      </header>

      {!CONTRACTS_CONFIGURED && (
        <div className="notice">⚠ Contract addresses in <span className="num">src/config.ts</span> are still placeholders (zero addresses). Prices below show the configured initial display prices; on-chain panels activate after the deploy step patches <span className="num">config.ts</span> and rebuilds.</div>
      )}
      {msg && <div className={msg.kind === 'ok' ? 'ok' : 'error'} style={{ marginTop: 12 }}>{msg.text}</div>}

      <div className="grid">
        {/* Prices */}
        <section className="panel">
          <h2>Oracle Prices {priceSource === 'oracle' ? '· live (ProgrammableStockOracle.getPrice)' : '· initial display prices'}</h2>
          {STOCK_TOKENS.map((t) => (
            <div className="row" key={t.key}>
              <span><span className="symbol">{t.symbol}</span> <span className="muted">{t.name}</span></span>
              <span className="price">${fmtUsd(prices[t.key] ?? t.initialPrice)}</span>
            </div>
          ))}
          <div className="muted" style={{ marginTop: 8 }}>Oracle prices are USD per token, scaled by 1e18 on-chain.</div>
        </section>

        {/* Portfolio */}
        <section className="panel">
          <h2>Vault Portfolio (AgenticStockVault)</h2>
          {portfolio ? (
            <>
              <div className="row"><span className="muted">NAV (nav())</span><span className="num">${fmtUsd(usdcUnitsToNumber(portfolio.nav))} tUSDC</span></div>
              <div className="row"><span className="muted">Cash (tUSDC in vault)</span><span className="num">${fmtUsd(usdcUnitsToNumber(portfolio.cash))}</span></div>
              <div className="row"><span className="muted">Invested (NAV − cash)</span><span className="num">${fmtUsd(usdcUnitsToNumber(invested))}</span></div>
              <div className="row"><span className="muted">Policy cap (maxAllocBps)</span><span className="num">{fmtPctFromBps(portfolio.maxAllocBps)}</span></div>
              <div className="row"><span className="muted">Stop-loss (stopLossBps)</span><span className="num">{fmtPctFromBps(portfolio.stopLossBps)}</span></div>
              <div className="row"><span className="muted">Rebalance cooldown</span><span className="num">{portfolio.cooldownSeconds.toString()}s</span></div>
              <div style={{ marginTop: 14 }}>
                {STOCK_TOKENS.map((t) => {
                  const pct = Number(portfolio.allocBps[t.key] ?? 0n) / 100;
                  const br = !!portfolio.breached[t.key];
                  return (
                    <div key={t.key}>
                      <div className="row" style={{ border: 'none', paddingBottom: 0 }}>
                        <span className="symbol">{t.symbol}</span>
                        <span style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                          <span className="num">{pct.toFixed(2)}% / cap {capPct.toFixed(0)}%</span>
                          <span className={br ? 'pill breached' : 'pill'}>{br ? 'BREACHED' : 'OK'}</span>
                        </span>
                      </div>
                      <div className="bar"><div className={pct > capPct ? 'fill over' : 'fill'} style={{ width: `${Math.min(pct, 100)}%` }} /><div className="cap" style={{ left: `${capPct}%` }} /></div>
                    </div>
                  );
                })}
              </div>
            </>
          ) : (
            <p className="muted">{CONTRACTS_CONFIGURED ? 'Reading vault state…' : 'Vault reads activate once real contract addresses are patched into src/config.ts. Policy defaults in the contract: 40% max allocation per stock, 8% stop-loss circuit breaker, 300s rebalance cooldown.'}</p>
          )}
        </section>

        {/* Faucet */}
        <section className="panel">
          <h2>Test Token Faucet (MockToken.faucet)</h2>
          {CONFIG.tokens.map((t) => (
            <div className="row" key={t.key}>
              <span><span className="symbol">{t.symbol}</span> <span className="muted">{t.decimals} decimals</span></span>
              {hasInjectedWallet()
                ? <button className="btn" disabled={!!busy || !isConfigured(tokenAddress(t))} onClick={() => doFaucet(t)}>{busy === `Faucet ${t.symbol}` ? 'Claiming…' : 'Claim'}</button>
                : <span className="hash">{tokenAddress(t)}</span>}
            </div>
          ))}
          {!hasInjectedWallet() && <p className="muted">No wallet detected. To claim manually: connect a wallet on Base Sepolia, open the token contract address above on BaseScan, and call <span className="num">faucet()</span>. Faucets are rate-limited per address by the contract.</p>}
        </section>

        {/* Deposit */}
        <section className="panel">
          <h2>Deposit tUSDC into Vault</h2>
          <p className="muted">Approves the vault for the amount, then calls <span className="num">AgenticStockVault.deposit(amount)</span>. Shares are minted pro-rata to NAV.</p>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', alignItems: 'center' }}>
            <input className="amount" value={depositAmt} onChange={(e) => setDepositAmt(e.target.value)} inputMode="decimal" aria-label="Deposit amount in tUSDC" />
            <span className="muted">tUSDC</span>
            <button className="btn primary" disabled={!wallet || !!busy || !CONTRACTS_CONFIGURED} onClick={doDeposit}>{busy === 'Deposit tUSDC' ? 'Depositing…' : 'Approve + Deposit'}</button>
          </div>
          {!wallet && <p className="muted" style={{ marginTop: 8 }}>Connect a wallet to deposit. Without one, this panel is read-only — the rest of the terminal still works.</p>}
        </section>

        {/* Scenarios */}
        <section className="panel">
          <h2>Oracle Scenario Engine (owner-only)</h2>
          <p className="muted">ProgrammableStockOracle scenario functions move the selected token's synthetic price. They are owner-only on-chain — calls from any other wallet will revert, and the error is shown honestly above.</p>
          <label className="muted">Token&nbsp;
            <select className="token" value={scenarioToken.key} onChange={(e) => setScenarioToken(STOCK_TOKENS.find((t) => t.key === e.target.value) ?? STOCK_TOKENS[0])}>
              {STOCK_TOKENS.map((t) => <option key={t.key} value={t.key}>{t.symbol}</option>)}
            </select>
          </label>
          <div className="btnrow">
            <button className="btn primary" disabled={!!busy} onClick={() => doScenario('bullRun', `Bull Run ${scenarioToken.symbol}`)}>Bull Run +15%</button>
            <button className="btn danger" disabled={!!busy} onClick={() => doScenario('flashCrash', `Flash Crash ${scenarioToken.symbol}`)}>Flash Crash −12%</button>
            <button className="btn" disabled={!!busy} onClick={() => doScenario('earningsSpike', `Earnings Spike ${scenarioToken.symbol}`)}>Earnings Spike +9%</button>
          </div>
          {!wallet && <p className="muted" style={{ marginTop: 8 }}>No wallet connected — scenario buttons need the demo owner wallet.</p>}
        </section>

        {/* Addresses */}
        <section className="panel">
          <h2>Contracts · Base Sepolia</h2>
          {([...CONFIG.tokens.map((t) => ({ label: t.symbol, addr: tokenAddress(t) })), { label: 'Oracle', addr: CONFIG.addresses.oracle }, { label: 'Exchange', addr: CONFIG.addresses.exchange }, { label: 'Vault', addr: CONFIG.addresses.vault }]).map((r) => (
            <div className="row" key={r.label}><span className="symbol">{r.label}</span>
              {isConfigured(r.addr)
                ? <a className="hash" href={`${CONFIG.explorerUrl}/address/${r.addr}`} target="_blank" rel="noreferrer">{r.addr}</a>
                : <span className="hash">not deployed yet (zero address)</span>}
            </div>
          ))}
        </section>

        {/* Feed */}
        <section className="panel wide">
          <h2>Live Agent Decision Feed</h2>
          {feedError && <p className="error">Could not load agent-feed.json: {feedError}</p>}
          {feed.length === 0 && !feedError && <p className="muted">No agent decisions recorded yet.</p>}
          {feed.map((e, i) => {
            const blocked = (e.status || '').toUpperCase().includes('BLOCK');
            const realTx = e.txHash && e.txHash !== ZERO_HASH;
            return (
              <article className={blocked ? 'feed blocked' : 'feed'} key={e.id ?? i}>
                <div style={{ display: 'flex', justifyContent: 'space-between', gap: 10, flexWrap: 'wrap' }}>
                  <strong>{e.label}</strong>
                  <span className={blocked ? 'status blocked' : 'status'}>{e.status}</span>
                </div>
                <p style={{ margin: '8px 0' }}>{e.summary}</p>
                <div className="hash">reasoningHash: {e.reasoningHash}</div>
                {e.timestamp && <div className="muted">{e.timestamp}</div>}
                {realTx
                  ? <a href={`${CONFIG.explorerUrl}/tx/${e.txHash}`} target="_blank" rel="noreferrer">View transaction on BaseScan ↗</a>
                  : <span className="muted">No on-chain transaction (sample / blocked before execution).</span>}
              </article>
            );
          })}
        </section>
      </div>

      <footer className="disclaimer">
        <strong>Disclaimer:</strong> Testnet engineering prototype. All tokens (tUSDC, tNVDA, tAAPL, tTSLA, tSPY) are simulated ERC-20s on Base Sepolia with no monetary value. Nothing here is a security, an investment offer, or financial advice.
      </footer>
    </div>
  );
}
