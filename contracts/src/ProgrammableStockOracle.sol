// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title ProgrammableStockOracle — deterministic on-chain price feed with
///        programmable volatility scenarios for the BaseGuard Equity Agent.
/// @notice TESTNET SIMULATION ONLY. Prices are synthetic, set by the contract
///         owner to rehearse market scenarios (bull run, flash crash, earnings
///         spike). They do not track any real security or market.
/// @dev Prices are USD per whole token, scaled by 1e18. Every update appends to
///      a per-token history so the vault can measure price movement over a
///      trailing window (used by the on-chain circuit breaker).
contract ProgrammableStockOracle {
    address public owner;

    struct Observation {
        uint64 timestamp;
        uint256 price; // 1e18-scaled USD
    }

    mapping(address => uint256) public currentPrice;
    mapping(address => Observation[]) private _history;

    event PriceUpdated(address indexed token, uint256 oldPrice, uint256 newPrice, string reason);
    event OwnershipTransferred(address indexed from, address indexed to);

    error NotOwner();
    error ZeroPrice();
    error NoPrice(address token);

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    function transferOwnership(address to) external onlyOwner {
        emit OwnershipTransferred(owner, to);
        owner = to;
    }

    function setPrice(address token, uint256 price, string calldata reason) public onlyOwner {
        _setPrice(token, price, reason);
    }

    function setPrices(address[] calldata tokens, uint256[] calldata prices) external onlyOwner {
        require(tokens.length == prices.length, "length mismatch");
        for (uint256 i = 0; i < tokens.length; i++) {
            _setPrice(tokens[i], prices[i], "INIT");
        }
    }

    /// @notice Apply a basis-point move to the current price (scenario engine).
    function applyScenario(address token, int256 bpsMove, string calldata reason) public onlyOwner {
        _applyScenario(token, bpsMove, reason);
    }

    function bullRun(address token) external onlyOwner {
        _applyScenario(token, 1_500, "BULL_RUN"); // +15%
    }

    function flashCrash(address token) external onlyOwner {
        _applyScenario(token, -1_200, "FLASH_CRASH"); // -12%
    }

    function earningsSpike(address token) external onlyOwner {
        _applyScenario(token, 900, "EARNINGS_SPIKE"); // +9%
    }

    function _applyScenario(address token, int256 bpsMove, string memory reason) internal {
        uint256 p = currentPrice[token];
        if (p == 0) revert NoPrice(token);
        uint256 np;
        if (bpsMove >= 0) {
            np = (p * (10_000 + uint256(bpsMove))) / 10_000;
        } else {
            np = (p * (10_000 - uint256(-bpsMove))) / 10_000;
        }
        _setPrice(token, np, reason);
    }

    function getPrice(address token) external view returns (uint256) {
        uint256 p = currentPrice[token];
        if (p == 0) revert NoPrice(token);
        return p;
    }

    /// @notice Latest recorded price at or before `secondsAgo` in the past.
    ///         If every observation is newer than that, returns the earliest
    ///         observation (best available). If no history, returns current.
    function getPriceAgo(address token, uint256 secondsAgo) external view returns (uint256) {
        Observation[] storage h = _history[token];
        uint256 len = h.length;
        if (len == 0) return currentPrice[token];
        uint256 target = block.timestamp > secondsAgo ? block.timestamp - secondsAgo : 0;
        uint256 steps = len > 512 ? 512 : len;
        for (uint256 i = 0; i < steps; i++) {
            Observation storage obs = h[len - 1 - i];
            if (obs.timestamp <= target) return obs.price;
        }
        return h[0].price;
    }

    function historyLength(address token) external view returns (uint256) {
        return _history[token].length;
    }

    function _setPrice(address token, uint256 price, string memory reason) internal {
        if (price == 0) revert ZeroPrice();
        uint256 old = currentPrice[token];
        currentPrice[token] = price;
        _history[token].push(Observation(uint64(block.timestamp), price));
        emit PriceUpdated(token, old, price, reason);
    }
}
