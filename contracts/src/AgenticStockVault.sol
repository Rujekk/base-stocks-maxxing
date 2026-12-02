// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MockToken} from "./MockToken.sol";
import {ProgrammableStockOracle} from "./ProgrammableStockOracle.sol";
import {MockExchange} from "./MockExchange.sol";

/// @title AgenticStockVault — programmable tokenized-stock vault with bounded
///        autonomous-agent execution, enforced entirely on-chain.
/// @notice TESTNET ENGINEERING PROTOTYPE (Base Sepolia). All assets are
///         simulated mock tokens with no monetary value. This is NOT a
///         security, NOT an investment product, and NOT financial advice.
/// @dev The vault owner sets a risk policy on-chain (max single-stock
///      allocation, stop-loss circuit breaker over a trailing window, and a
///      rebalance cooldown). A designated agent may call
///      `executeAgentRebalance` ONLY if every invariant holds; any violation
///      reverts. Every successful execution emits an audit event carrying the
///      keccak256 hash of the agent's off-chain reasoning log.
contract AgenticStockVault {
    MockToken public immutable usdc;
    ProgrammableStockOracle public immutable oracle;
    MockExchange public immutable exchange;

    address public owner;
    address public agent;

    address[] public stocks;
    mapping(address => bool) public isStock;

    // ---- On-chain policy guardrails (basis points / seconds) ----
    uint256 public maxAllocBps; // max target allocation per stock, e.g. 4000 = 40%
    uint256 public stopLossBps; // circuit-breaker drawdown threshold, e.g. 800 = 8%
    uint256 public breakerWindow; // trailing window for drawdown, e.g. 3600 = 1h
    uint256 public cooldownSeconds; // min seconds between agent rebalances
    uint256 public lastRebalanceAt;

    // ---- Share accounting ----
    uint256 public totalShares;
    mapping(address => uint256) public sharesOf;

    event Deposited(address indexed user, uint256 amount, uint256 sharesMinted);
    event Withdrawn(address indexed user, uint256 sharesBurned, uint256 amountOut);
    event PolicyUpdated(uint256 maxAllocBps, uint256 stopLossBps, uint256 breakerWindow, uint256 cooldownSeconds);
    event AgentUpdated(address indexed agent);
    event AgentRebalanceExecuted(
        address indexed agent, bytes32 indexed reasoningHash, string summary, uint256 navAfter, uint256 timestamp
    );

    error NotOwner();
    error NotAgent();
    error ZeroAmount();
    error ZeroNav();
    error UnsupportedToken(address token);
    error InvalidTargets();
    error AllocationCapExceeded(address token, uint256 targetBps, uint256 capBps);
    error CooldownActive(uint256 retryAt);
    error CircuitBreakerActive(address token, uint256 currentBps, uint256 targetBps);

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor(
        address _usdc,
        address _oracle,
        address _exchange,
        address[] memory _stocks,
        address _agent
    ) {
        usdc = MockToken(_usdc);
        oracle = ProgrammableStockOracle(_oracle);
        exchange = MockExchange(_exchange);
        owner = msg.sender;
        agent = _agent;
        for (uint256 i = 0; i < _stocks.length; i++) {
            stocks.push(_stocks[i]);
            isStock[_stocks[i]] = true;
        }
        // Default policy: 40% cap, 8% stop-loss over 1h, 5 min cooldown.
        maxAllocBps = 4_000;
        stopLossBps = 800;
        breakerWindow = 3_600;
        cooldownSeconds = 300;
    }

    // ---------------- Admin ----------------

    function setAgent(address _agent) external onlyOwner {
        agent = _agent;
        emit AgentUpdated(_agent);
    }

    function setPolicy(
        uint256 _maxAllocBps,
        uint256 _stopLossBps,
        uint256 _breakerWindow,
        uint256 _cooldownSeconds
    ) external onlyOwner {
        require(_maxAllocBps > 0 && _maxAllocBps <= 10_000, "bad cap");
        require(_stopLossBps > 0 && _stopLossBps < 10_000, "bad stop");
        maxAllocBps = _maxAllocBps;
        stopLossBps = _stopLossBps;
        breakerWindow = _breakerWindow;
        cooldownSeconds = _cooldownSeconds;
        emit PolicyUpdated(_maxAllocBps, _stopLossBps, _breakerWindow, _cooldownSeconds);
    }

    // ---------------- Views ----------------

    function stockCount() external view returns (uint256) {
        return stocks.length;
    }

    /// @notice Value of a stock position held by the vault, in tUSDC units (6dp).
    function positionValue(address token) public view returns (uint256) {
        uint256 bal = MockToken(token).balanceOf(address(this));
        if (bal == 0) return 0;
        return (bal * oracle.getPrice(token)) / 1e30;
    }

    /// @notice Total net asset value of the vault, in tUSDC units (6dp).
    function nav() public view returns (uint256 total) {
        total = usdc.balanceOf(address(this));
        for (uint256 i = 0; i < stocks.length; i++) {
            total += positionValue(stocks[i]);
        }
    }

    function currentAllocBps(address token) public view returns (uint256) {
        uint256 n = nav();
        if (n == 0) return 0;
        return (positionValue(token) * 10_000) / n;
    }

    /// @notice True if `token` has fallen more than stopLossBps within the
    ///         trailing breakerWindow (measured against oracle history).
    function breakerBreached(address token) public view returns (bool) {
        uint256 pNow = oracle.getPrice(token);
        uint256 pAgo = oracle.getPriceAgo(token, breakerWindow);
        if (pAgo == 0) return false;
        return pNow * 10_000 < pAgo * (10_000 - stopLossBps);
    }

    // ---------------- User flows ----------------

    function deposit(uint256 amount) external returns (uint256 sharesMinted) {
        if (amount == 0) revert ZeroAmount();
        uint256 navBefore = nav();
        usdc.transferFrom(msg.sender, address(this), amount);
        sharesMinted = (totalShares == 0 || navBefore == 0) ? amount : (amount * totalShares) / navBefore;
        totalShares += sharesMinted;
        sharesOf[msg.sender] += sharesMinted;
        emit Deposited(msg.sender, amount, sharesMinted);
    }

    function withdraw(uint256 shares) external returns (uint256 amountOut) {
        return _withdraw(msg.sender, shares);
    }

    /// @notice Withdraw the caller's entire position ("claim" in the demo UI).
    function claimAll() external returns (uint256) {
        return _withdraw(msg.sender, sharesOf[msg.sender]);
    }

    function _withdraw(address user, uint256 shares) internal returns (uint256 amountOut) {
        if (shares == 0 || sharesOf[user] < shares) revert ZeroAmount();
        uint256 navBefore = nav();
        uint256 owed = (shares * navBefore) / totalShares;
        sharesOf[user] -= shares;
        totalShares -= shares;
        uint256 usdcBal = usdc.balanceOf(address(this));
        if (usdcBal < owed) {
            _liquidate(owed - usdcBal, navBefore);
        }
        uint256 balNow = usdc.balanceOf(address(this));
        amountOut = owed <= balNow ? owed : balNow;
        usdc.transfer(user, amountOut);
        emit Withdrawn(user, shares, amountOut);
    }

    // ---------------- Bounded agent execution ----------------

    /// @notice Rebalance the vault toward `targetBps` (per token in `tokens`;
    ///         supported tokens not listed default to 0; the remainder stays in
    ///         tUSDC cash). Callable ONLY by the designated agent, ONLY when:
    ///         - the cooldown has elapsed,
    ///         - every target respects the max-allocation cap,
    ///         - no circuit-breaker-breached token would be increased.
    ///         Any violation reverts — the agent cannot bypass the policy.
    function executeAgentRebalance(
        address[] calldata tokens,
        uint256[] calldata targetBps,
        bytes32 reasoningHash,
        string calldata summary
    ) external {
        if (msg.sender != agent) revert NotAgent();
        if (lastRebalanceAt != 0) {
            uint256 retryAt = lastRebalanceAt + cooldownSeconds;
            if (block.timestamp < retryAt) revert CooldownActive(retryAt);
        }
        if (tokens.length != targetBps.length || tokens.length == 0) revert InvalidTargets();

        uint256 navBefore = nav();
        if (navBefore == 0) revert ZeroNav();

        uint256 sum;
        for (uint256 i = 0; i < tokens.length; i++) {
            address token = tokens[i];
            if (!isStock[token]) revert UnsupportedToken(token);
            uint256 target = targetBps[i];
            if (target > maxAllocBps) revert AllocationCapExceeded(token, target, maxAllocBps);
            sum += target;
        }
        if (sum > 10_000) revert InvalidTargets();

        // Circuit breaker: a breached token may only be held or reduced.
        for (uint256 i = 0; i < tokens.length; i++) {
            address token = tokens[i];
            if (breakerBreached(token)) {
                uint256 cur = currentAllocBps(token);
                if (targetBps[i] > cur) revert CircuitBreakerActive(token, cur, targetBps[i]);
            }
        }

        // Build the full target map (unlisted supported tokens -> 0).
        // Sells first, then buys, so cash is available for purchases.
        for (uint256 i = 0; i < stocks.length; i++) {
            address token = stocks[i];
            uint256 target = _targetOf(tokens, targetBps, token);
            uint256 targetValue = (navBefore * target) / 10_000;
            uint256 curValue = positionValue(token);
            if (curValue > targetValue) {
                uint256 diffValue = curValue - targetValue;
                uint256 price = oracle.getPrice(token);
                uint256 sellAmt = (diffValue * 1e30) / price;
                uint256 bal = MockToken(token).balanceOf(address(this));
                if (sellAmt > bal) sellAmt = bal;
                if (sellAmt > 0) {
                    _ensureAllowance(token, address(exchange), sellAmt);
                    exchange.sell(token, sellAmt, address(this));
                }
            }
        }
        for (uint256 i = 0; i < stocks.length; i++) {
            address token = stocks[i];
            uint256 target = _targetOf(tokens, targetBps, token);
            uint256 targetValue = (navBefore * target) / 10_000;
            uint256 curValue = positionValue(token);
            if (targetValue > curValue) {
                uint256 diffValue = targetValue - curValue;
                uint256 cash = usdc.balanceOf(address(this));
                if (diffValue > cash) diffValue = cash;
                if (diffValue > 0) {
                    _ensureAllowance(address(usdc), address(exchange), diffValue);
                    exchange.buy(token, diffValue, address(this));
                }
            }
        }

        lastRebalanceAt = block.timestamp;
        emit AgentRebalanceExecuted(msg.sender, reasoningHash, summary, nav(), block.timestamp);
    }

    // ---------------- Internals ----------------

    function _targetOf(address[] calldata tokens, uint256[] calldata targetBps, address token)
        internal
        pure
        returns (uint256)
    {
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokens[i] == token) return targetBps[i];
        }
        return 0;
    }

    function _liquidate(uint256 shortfall, uint256 navBefore) internal {
        // Sell a pro-rata slice of every stock position to raise `shortfall`.
        uint256 stockValueTotal;
        for (uint256 i = 0; i < stocks.length; i++) {
            stockValueTotal += positionValue(stocks[i]);
        }
        if (stockValueTotal == 0) return;
        for (uint256 i = 0; i < stocks.length; i++) {
            address token = stocks[i];
            uint256 pv = positionValue(token);
            if (pv == 0) continue;
            uint256 sellValue = (shortfall * pv) / stockValueTotal;
            if (sellValue == 0) continue;
            uint256 price = oracle.getPrice(token);
            uint256 sellAmt = (sellValue * 1e30) / price;
            uint256 bal = MockToken(token).balanceOf(address(this));
            if (sellAmt > bal) sellAmt = bal;
            if (sellAmt == 0) continue;
            _ensureAllowance(token, address(exchange), sellAmt);
            exchange.sell(token, sellAmt, address(this));
        }
        (navBefore); // silence unused warning in older compilers
    }

    function _ensureAllowance(address token, address spender, uint256 amount) internal {
        MockToken t = MockToken(token);
        if (t.allowance(address(this), spender) < amount) {
            t.approve(spender, type(uint256).max);
        }
    }
}
