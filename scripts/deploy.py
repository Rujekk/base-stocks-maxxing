#!/usr/bin/env python3
"""Deploy the BaseGuard Equity Agent suite to Base Sepolia (chainId 84532).

Reads the deployer key from ~/workspace/base-stocks-maxxing-keys/deployer.env
(never printed). Writes contracts/deployments.json + proofs/deploy_txs.json.
Exits with code 2 and prints NO_GAS if the deployer has no testnet ETH.
"""
import json
import os
import subprocess
import sys
import time

ROOT = os.path.expanduser("~/workspace/base-stocks-maxxing")
KEYS = os.path.expanduser("~/workspace/base-stocks-maxxing-keys/deployer.env")
RPC = "https://sepolia.base.org"
CAST = os.path.expanduser("~/workspace/tools/foundry/cast")


def load_env(path):
    env = {}
    with open(path) as f:
        for line in f:
            line = line.strip()
            if line and "=" in line:
                k, v = line.split("=", 1)
                env[k] = v
    return env


ENV = load_env(KEYS)
PK = ENV["PRIVATE_KEY"]
ADDR = ENV["DEPLOYER_ADDRESS"]


def run(args, check=True):
    r = subprocess.run(args, capture_output=True, text=True, timeout=180)
    if check and r.returncode != 0:
        raise RuntimeError(f"cmd failed: {' '.join(args[:3])}...\n{r.stdout}\n{r.stderr}")
    return r


def cast_call(contract, sig, *args):
    out = run([CAST, "call", contract, sig, *args, "--rpc-url", RPC]).stdout.strip()
    return out


def send(contract, sig, *args, value=None):
    """Send a tx to an existing contract; returns (txHash, status)."""
    cmd = [CAST, "send", contract, sig, *args, "--rpc-url", RPC, "--private-key", PK, "--json"]
    if value:
        cmd += ["--value", value]
    r = run(cmd, check=False)
    try:
        data = json.loads(r.stdout)
        return data["transactionHash"], int(data["status"], 16)
    except Exception:
        raise RuntimeError(f"send failed for {sig}: {r.stdout} {r.stderr}")


def deploy(artifact, *ctor_args):
    with open(os.path.join(ROOT, "contracts/out", artifact)) as f:
        art = json.load(f)
    bytecode = art["bytecode"]["object"]
    if ctor_args:
        sig = ctor_args[0]
        enc = run([CAST, "abi-encode", sig, *ctor_args[1:]]).stdout.strip()
        bytecode = bytecode + enc[2:]
    r = run([CAST, "send", "--rpc-url", RPC, "--private-key", PK, "--json", "--create", bytecode])
    data = json.loads(r.stdout)
    return data["contractAddress"], data["transactionHash"], int(data["status"], 16)


def main():
    bal = run([CAST, "balance", ADDR, "--rpc-url", RPC]).stdout.strip()
    print(f"deployer {ADDR} balance: {bal} wei")
    if int(bal) == 0:
        print("NO_GAS: deployer wallet has no Base Sepolia ETH. Fund it from a free faucet first.")
        sys.exit(2)

    txs = []

    def rec(label, h, s):
        txs.append({"label": label, "txHash": h, "status": "success" if s == 1 else "reverted"})
        print(f"  {label}: {h} status={s}")

    print("Deploying MockTokens...")
    usdc, h, s = deploy("MockToken.sol/MockToken.json",
                        "constructor(string,string,uint8,uint256,uint256)",
                        "Test USD Coin (Simulated)", "tUSDC", "6", str(10_000 * 10**6), "3600")
    rec("deploy tUSDC", h, s)
    nvda, h, s = deploy("MockToken.sol/MockToken.json",
                        "constructor(string,string,uint8,uint256,uint256)",
                        "Tokenized NVIDIA (Simulated)", "tNVDA", "18", str(100 * 10**18), "3600")
    rec("deploy tNVDA", h, s)
    aapl, h, s = deploy("MockToken.sol/MockToken.json",
                        "constructor(string,string,uint8,uint256,uint256)",
                        "Tokenized Apple (Simulated)", "tAAPL", "18", str(100 * 10**18), "3600")
    rec("deploy tAAPL", h, s)
    tsla, h, s = deploy("MockToken.sol/MockToken.json",
                        "constructor(string,string,uint8,uint256,uint256)",
                        "Tokenized Tesla (Simulated)", "tTSLA", "18", str(100 * 10**18), "3600")
    rec("deploy tTSLA", h, s)
    spy, h, s = deploy("MockToken.sol/MockToken.json",
                       "constructor(string,string,uint8,uint256,uint256)",
                       "Tokenized S&P 500 (Simulated)", "tSPY", "18", str(100 * 10**18), "3600")
    rec("deploy tSPY", h, s)

    print("Deploying Oracle / Exchange / Vault...")
    oracle, h, s = deploy("ProgrammableStockOracle.sol/ProgrammableStockOracle.json")
    rec("deploy ProgrammableStockOracle", h, s)
    exchange, h, s = deploy("MockExchange.sol/MockExchange.json",
                            "constructor(address,address)", oracle, usdc)
    rec("deploy MockExchange", h, s)
    stocks = f"[{nvda},{aapl},{tsla},{spy}]"
    vault, h, s = deploy("AgenticStockVault.sol/AgenticStockVault.json",
                         "constructor(address,address,address,address[],address)",
                         usdc, oracle, exchange, stocks, ADDR)
    rec("deploy AgenticStockVault", h, s)

    print("Setting initial prices...")
    prices = [str(int(187.42 * 10**18)), str(int(232.15 * 10**18)),
              str(int(342.74 * 10**18)), str(int(598.31 * 10**18))]
    h, s = send(oracle, "setPrices(address[],uint256[])", stocks,
                "[" + ",".join(prices) + "]")
    rec("oracle.setPrices (INIT)", h, s)

    print("Seeding exchange inventory via public faucets...")
    for name, tok in [("tUSDC", usdc), ("tNVDA", nvda), ("tAAPL", aapl), ("tTSLA", tsla), ("tSPY", spy)]:
        h, s = send(tok, "faucetFor(address)", exchange)
        rec(f"{name}.faucetFor(exchange)", h, s)

    print("Setting demo policy (cap 40%, stop-loss 8%/1h, cooldown 30s)...")
    h, s = send(vault, "setPolicy(uint256,uint256,uint256,uint256)", "4000", "800", "3600", "30")
    rec("vault.setPolicy", h, s)

    dep = {
        "project": "BaseGuard Equity Agent",
        "network": "Base Sepolia",
        "chainId": 84532,
        "rpc": RPC,
        "explorer": "https://sepolia.basescan.org",
        "deployer": ADDR,
        "agent": ADDR,
        "deployedAt": int(time.time()),
        "contracts": {
            "tUSDC": usdc, "tNVDA": nvda, "tAAPL": aapl, "tTSLA": tsla, "tSPY": spy,
            "ProgrammableStockOracle": oracle, "MockExchange": exchange, "AgenticStockVault": vault,
        },
        "initialPricesUSD": {"tNVDA": 187.42, "tAAPL": 232.15, "tTSLA": 342.74, "tSPY": 598.31},
        "policy": {"maxAllocBps": 4000, "stopLossBps": 800, "breakerWindowSeconds": 3600, "cooldownSeconds": 30},
    }
    with open(os.path.join(ROOT, "contracts/deployments.json"), "w") as f:
        json.dump(dep, f, indent=2)
    with open(os.path.join(ROOT, "proofs/deploy_txs.json"), "w") as f:
        json.dump(txs, f, indent=2)
    print(json.dumps(dep["contracts"], indent=2))
    print("DEPLOY_OK")


if __name__ == "__main__":
    main()
