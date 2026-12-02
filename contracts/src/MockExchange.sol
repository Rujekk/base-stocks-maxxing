// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MockToken} from "./MockToken.sol";
import {ProgrammableStockOracle} from "./ProgrammableStockOracle.sol";

/// @title MockExchange — zero-fee simulated liquidity venue priced by the oracle.
/// @notice TESTNET SIMULATION ONLY. Holds inventory of the mock tokens and swaps
///         at oracle prices so the vault's positions are backed by real ERC-20
///         balances on testnet. Not a real exchange; no real assets exist here.
/// @dev Assumes every stock token uses 18 decimals and the quote token (tUSDC)
///      uses 6 decimals. Prices are 1e18-scaled USD, so:
///      value in tUSDC units (6dp) = tokenAmount * price / 1e30.
contract MockExchange {
    ProgrammableStockOracle public immutable oracle;
    MockToken public immutable usdc;

    event Swap(
        address indexed trader,
        address indexed tokenIn,
        address indexed tokenOut,
        uint256 amountIn,
        uint256 amountOut
    );

    error InsufficientInventory(address token, uint256 have, uint256 want);

    constructor(address _oracle, address _usdc) {
        oracle = ProgrammableStockOracle(_oracle);
        usdc = MockToken(_usdc);
    }

    /// @notice Buy `stockToken` paying tUSDC. Stock is sent to `to`.
    /// @return stockOut amount of stock tokens (18dp) delivered.
    function buy(address stockToken, uint256 usdcAmount, address to) external returns (uint256 stockOut) {
        uint256 price = oracle.getPrice(stockToken);
        stockOut = (usdcAmount * 1e30) / price;
        MockToken stock = MockToken(stockToken);
        uint256 inv = stock.balanceOf(address(this));
        if (inv < stockOut) revert InsufficientInventory(stockToken, inv, stockOut);
        usdc.transferFrom(msg.sender, address(this), usdcAmount);
        stock.transfer(to, stockOut);
        emit Swap(msg.sender, address(usdc), stockToken, usdcAmount, stockOut);
    }

    /// @notice Sell `stockToken` receiving tUSDC. Proceeds are sent to `to`.
    /// @return usdcOut amount of tUSDC (6dp) delivered.
    function sell(address stockToken, uint256 stockAmount, address to) external returns (uint256 usdcOut) {
        uint256 price = oracle.getPrice(stockToken);
        usdcOut = (stockAmount * price) / 1e30;
        uint256 inv = usdc.balanceOf(address(this));
        if (inv < usdcOut) revert InsufficientInventory(address(usdc), inv, usdcOut);
        MockToken(stockToken).transferFrom(msg.sender, address(this), stockAmount);
        usdc.transfer(to, usdcOut);
        emit Swap(msg.sender, stockToken, address(usdc), stockAmount, usdcOut);
    }
}
