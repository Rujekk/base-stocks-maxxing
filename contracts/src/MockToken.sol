// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title MockToken — simulated ERC-20 for Base Sepolia testnet demos.
/// @notice TESTNET SIMULATION ONLY. This token has no monetary value, is not a
///         security, and does not represent any real-world asset. Used by the
///         BaseGuard Equity Agent prototype for education/research purposes.
/// @dev Minimal self-contained ERC-20 with a rate-limited public faucet so
///      judges can obtain test tokens without any purchase or deposit.
contract MockToken {
    string public name;
    string public symbol;
    uint8 public immutable decimals;
    uint256 public totalSupply;

    uint256 public immutable faucetAmount;
    uint256 public immutable faucetCooldown;
    mapping(address => uint256) public lastFaucetClaim;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event FaucetClaimed(address indexed recipient, uint256 amount);

    error InsufficientBalance(address from, uint256 have, uint256 want);
    error InsufficientAllowance(address spender, uint256 have, uint256 want);
    error FaucetCooldownActive(address recipient, uint256 retryAt);
    error ZeroAddress();

    constructor(
        string memory _name,
        string memory _symbol,
        uint8 _decimals,
        uint256 _faucetAmount,
        uint256 _faucetCooldown
    ) {
        name = _name;
        symbol = _symbol;
        decimals = _decimals;
        faucetAmount = _faucetAmount;
        faucetCooldown = _faucetCooldown;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert InsufficientAllowance(msg.sender, allowed, amount);
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    /// @notice Claim test tokens for yourself. Rate-limited per address.
    function faucet() external {
        _faucet(msg.sender);
    }

    /// @notice Claim test tokens for another address (e.g. seeding a contract).
    ///         Rate limit applies to the recipient.
    function faucetFor(address to) external {
        _faucet(to);
    }

    function _faucet(address to) internal {
        if (to == address(0)) revert ZeroAddress();
        uint256 last = lastFaucetClaim[to];
        if (last != 0 && block.timestamp < last + faucetCooldown) {
            revert FaucetCooldownActive(to, last + faucetCooldown);
        }
        lastFaucetClaim[to] = block.timestamp;
        totalSupply += faucetAmount;
        balanceOf[to] += faucetAmount;
        emit Transfer(address(0), to, faucetAmount);
        emit FaucetClaimed(to, faucetAmount);
    }

    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0)) revert ZeroAddress();
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance(from, bal, amount);
        balanceOf[from] = bal - amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}
