// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MockToken} from "../src/MockToken.sol";
import {ProgrammableStockOracle} from "../src/ProgrammableStockOracle.sol";
import {MockExchange} from "../src/MockExchange.sol";
import {AgenticStockVault} from "../src/AgenticStockVault.sol";

/// @dev Minimal cheatcode interface (avoids an external forge-std dependency).
interface Vm {
    function warp(uint256 newTimestamp) external;
    function prank(address msgSender) external;
    function expectRevert() external;
    function expectRevert(bytes4 revertData) external;
    function expectRevert(bytes calldata revertData) external;
    function expectEmit(bool checkTopic1, bool checkTopic2, bool checkTopic3, bool checkData) external;
}

contract BaseGuardTest {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    address internal constant AGENT = address(0xA6E77);
    address internal constant STRANGER = address(0x57A9);

    uint256 internal constant P_NVDA = 187.42e18;
    uint256 internal constant P_AAPL = 232.15e18;
    uint256 internal constant P_TSLA = 342.74e18;
    uint256 internal constant P_SPY = 598.31e18;

    MockToken internal usdc;
    MockToken internal nvda;
    MockToken internal aapl;
    MockToken internal tsla;
    MockToken internal spy;
    ProgrammableStockOracle internal oracle;
    MockExchange internal exchange;
    AgenticStockVault internal vault;

    event AgentRebalanceExecuted(
        address indexed agent, bytes32 indexed reasoningHash, string summary, uint256 navAfter, uint256 timestamp
    );

    function setUp() public {
        usdc = new MockToken("Test USD Coin (Simulated)", "tUSDC", 6, 10_000e6, 3_600);
        nvda = new MockToken("Tokenized NVIDIA (Simulated)", "tNVDA", 18, 100e18, 3_600);
        aapl = new MockToken("Tokenized Apple (Simulated)", "tAAPL", 18, 100e18, 3_600);
        tsla = new MockToken("Tokenized Tesla (Simulated)", "tTSLA", 18, 100e18, 3_600);
        spy = new MockToken("Tokenized S&P 500 (Simulated)", "tSPY", 18, 100e18, 3_600);

        oracle = new ProgrammableStockOracle();
        exchange = new MockExchange(address(oracle), address(usdc));

        address[] memory stocks = new address[](4);
        stocks[0] = address(nvda);
        stocks[1] = address(aapl);
        stocks[2] = address(tsla);
        stocks[3] = address(spy);
        vault = new AgenticStockVault(address(usdc), address(oracle), address(exchange), stocks, AGENT);

        address[] memory tokens = new address[](4);
        tokens[0] = address(nvda);
        tokens[1] = address(aapl);
        tokens[2] = address(tsla);
        tokens[3] = address(spy);
        uint256[] memory prices = new uint256[](4);
        prices[0] = P_NVDA;
        prices[1] = P_AAPL;
        prices[2] = P_TSLA;
        prices[3] = P_SPY;
        oracle.setPrices(tokens, prices);

        // Seed exchange inventory from the public faucets.
        usdc.faucetFor(address(exchange));
        nvda.faucetFor(address(exchange));
        aapl.faucetFor(address(exchange));
        tsla.faucetFor(address(exchange));
        spy.faucetFor(address(exchange));

        // Fund this contract (the vault owner / demo user).
        usdc.faucet();
    }

    // ---------- helpers ----------

    function assertEq(uint256 a, uint256 b, string memory m) internal pure {
        if (a != b) revert(m);
    }

    function assertTrue(bool c, string memory m) internal pure {
        if (!c) revert(m);
    }

    function assertApproxBps(uint256 a, uint256 b, uint256 tolBps, string memory m) internal pure {
        uint256 diff = a > b ? a - b : b - a;
        uint256 tol = (b * tolBps) / 10_000 + 1;
        if (diff > tol) revert(m);
    }

    function _deposit(uint256 amount) internal {
        usdc.approve(address(vault), amount);
        vault.deposit(amount);
    }

    function _targets(uint256 n, uint256 a, uint256 t, uint256 s)
        internal
        view
        returns (address[] memory tokens, uint256[] memory bps)
    {
        tokens = new address[](4);
        tokens[0] = address(nvda);
        tokens[1] = address(aapl);
        tokens[2] = address(tsla);
        tokens[3] = address(spy);
        bps = new uint256[](4);
        bps[0] = n;
        bps[1] = a;
        bps[2] = t;
        bps[3] = s;
    }

    // ---------- MockToken ----------

    function testTokenTransferApproveTransferFrom() public {
        usdc.transfer(STRANGER, 100e6);
        assertEq(usdc.balanceOf(STRANGER), 100e6, "transfer failed");
        usdc.approve(STRANGER, 50e6);
        vm.prank(STRANGER);
        usdc.transferFrom(address(this), STRANGER, 50e6);
        assertEq(usdc.balanceOf(STRANGER), 150e6, "transferFrom failed");
    }

    function testFaucetRateLimit() public {
        // setUp already claimed for this contract at t=1.
        vm.expectRevert(
            abi.encodeWithSelector(MockToken.FaucetCooldownActive.selector, address(this), uint256(1 + 3_600))
        );
        usdc.faucet();
        vm.warp(block.timestamp + 3_601);
        uint256 before = usdc.balanceOf(address(this));
        usdc.faucet();
        assertEq(usdc.balanceOf(address(this)), before + 10_000e6, "second claim after cooldown failed");
    }

    function testFaucetFor() public {
        nvda.faucetFor(STRANGER);
        assertEq(nvda.balanceOf(STRANGER), 100e18, "faucetFor failed");
    }

    // ---------- Oracle ----------

    function testOracleScenarioMoves() public {
        oracle.flashCrash(address(nvda));
        assertApproxBps(oracle.getPrice(address(nvda)), (P_NVDA * 8_800) / 10_000, 1, "crash -12% wrong");
        oracle.bullRun(address(nvda));
        uint256 crashed = (P_NVDA * 8_800) / 10_000;
        assertApproxBps(oracle.getPrice(address(nvda)), (crashed * 11_500) / 10_000, 1, "bull +15% wrong");
        oracle.earningsSpike(address(aapl));
        assertApproxBps(oracle.getPrice(address(aapl)), (P_AAPL * 10_900) / 10_000, 1, "spike +9% wrong");
    }

    function testGetPriceAgo() public {
        vm.warp(10_000);
        oracle.setPrice(address(nvda), 200e18, "MOVE");
        uint256 ago = oracle.getPriceAgo(address(nvda), 3_600);
        assertEq(ago, P_NVDA, "price ago should be the initial observation");
        uint256 nowP = oracle.getPriceAgo(address(nvda), 0);
        assertEq(nowP, 200e18, "price ago 0 should be latest");
    }

    // ---------- Exchange ----------

    function testExchangeBuySellRoundtrip() public {
        usdc.approve(address(exchange), 1_000e6);
        uint256 stockOut = exchange.buy(address(nvda), 1_000e6, address(this));
        assertApproxBps(stockOut, (1_000e6 * 1e30) / P_NVDA, 1, "buy amount wrong");
        nvda.approve(address(exchange), stockOut);
        uint256 usdcOut = exchange.sell(address(nvda), stockOut, address(this));
        assertApproxBps(usdcOut, 1_000e6, 10, "roundtrip should return ~1000 tUSDC");
    }

    // ---------- Vault: user flows ----------

    function testDepositAndWithdraw() public {
        uint256 balBefore = usdc.balanceOf(address(this));
        _deposit(1_000e6);
        assertEq(vault.sharesOf(address(this)), 1_000e6, "first deposit should mint 1:1 shares");
        assertEq(vault.nav(), 1_000e6, "nav should equal deposit while in cash");
        uint256 out = vault.withdraw(400e6);
        assertEq(out, 400e6, "withdraw should return exact tUSDC while in cash");
        assertEq(usdc.balanceOf(address(this)), balBefore - 600e6, "balance mismatch after withdraw");
    }

    function testDepositZeroReverts() public {
        vm.expectRevert(AgenticStockVault.ZeroAmount.selector);
        vault.deposit(0);
    }

    function testWithdrawAfterRebalanceLiquidates() public {
        _deposit(1_000e6);
        (address[] memory tokens, uint256[] memory bps) = _targets(3_000, 3_000, 0, 0);
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(uint256(1)), "initial allocation");
        uint256 out = vault.withdraw(vault.sharesOf(address(this)));
        assertApproxBps(out, 1_000e6, 100, "full withdraw after rebalance should return ~deposit");
    }

    // ---------- Vault: agent guardrails ----------

    function testAgentRebalanceHappyPath() public {
        _deposit(1_000e6);
        (address[] memory tokens, uint256[] memory bps) = _targets(3_000, 3_000, 2_000, 0);
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(uint256(42)), "momentum + risk parity v1");
        assertApproxBps(vault.currentAllocBps(address(nvda)), 3_000, 200, "nvda alloc off target");
        assertApproxBps(vault.currentAllocBps(address(aapl)), 3_000, 200, "aapl alloc off target");
        assertApproxBps(vault.currentAllocBps(address(tsla)), 2_000, 200, "tsla alloc off target");
        assertEq(vault.lastRebalanceAt(), block.timestamp, "lastRebalanceAt not set");
        assertApproxBps(vault.nav(), 1_000e6, 100, "nav should be preserved by rebalance");
    }

    function testReasoningEventEmitted() public {
        _deposit(1_000e6);
        (address[] memory tokens, uint256[] memory bps) = _targets(2_500, 2_500, 0, 0);
        bytes32 rh = keccak256(bytes("reasoning log #1"));
        vm.expectEmit(true, true, false, false);
        emit AgentRebalanceExecuted(AGENT, rh, "audit me", 0, 0);
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, rh, "audit me");
    }

    function testRebalanceNonAgentReverts() public {
        _deposit(1_000e6);
        (address[] memory tokens, uint256[] memory bps) = _targets(3_000, 0, 0, 0);
        vm.expectRevert(AgenticStockVault.NotAgent.selector);
        vault.executeAgentRebalance(tokens, bps, bytes32(0), "intruder");
    }

    function testRebalanceCapExceededReverts() public {
        _deposit(1_000e6);
        (address[] memory tokens, uint256[] memory bps) = _targets(6_000, 0, 0, 0);
        vm.expectRevert(
            abi.encodeWithSelector(
                AgenticStockVault.AllocationCapExceeded.selector, address(nvda), uint256(6_000), uint256(4_000)
            )
        );
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(0), "over-concentrated");
    }

    function testRebalanceSumOver100Reverts() public {
        _deposit(1_000e6);
        (address[] memory tokens, uint256[] memory bps) = _targets(4_000, 4_000, 2_000, 2_000);
        vm.expectRevert(AgenticStockVault.InvalidTargets.selector);
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(0), "sum 120%");
    }

    function testRebalanceUnsupportedTokenReverts() public {
        _deposit(1_000e6);
        address[] memory tokens = new address[](1);
        tokens[0] = STRANGER;
        uint256[] memory bps = new uint256[](1);
        bps[0] = 1_000;
        vm.expectRevert(abi.encodeWithSelector(AgenticStockVault.UnsupportedToken.selector, STRANGER));
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(0), "bad token");
    }

    function testRebalanceEmptyVaultReverts() public {
        (address[] memory tokens, uint256[] memory bps) = _targets(3_000, 0, 0, 0);
        vm.expectRevert(AgenticStockVault.ZeroNav.selector);
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(0), "nothing here");
    }

    function testCooldownReverts() public {
        _deposit(1_000e6);
        (address[] memory tokens, uint256[] memory bps) = _targets(3_000, 0, 0, 0);
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(uint256(1)), "first");
        // Default cooldown is 300s.
        vm.expectRevert(
            abi.encodeWithSelector(AgenticStockVault.CooldownActive.selector, block.timestamp + 300)
        );
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(uint256(2)), "too soon");
        vm.warp(block.timestamp + 301);
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(uint256(3)), "after cooldown");
    }

    function testCircuitBreakerBlocksIncreaseAllowsDerisk() public {
        vault.setPolicy(4_000, 800, 3_600, 0); // cooldown off for this test
        _deposit(1_000e6);
        (address[] memory tokens, uint256[] memory bps) = _targets(3_000, 3_000, 0, 0);
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(uint256(1)), "initial");

        vm.warp(block.timestamp + 600);
        oracle.flashCrash(address(nvda)); // -12% > 8% stop-loss
        assertTrue(vault.breakerBreached(address(nvda)), "breaker should be breached after -12%");

        (address[] memory t2, uint256[] memory b2) = _targets(3_500, 3_000, 0, 0);
        vm.expectRevert(
            abi.encodeWithSelector(
                AgenticStockVault.CircuitBreakerActive.selector,
                address(nvda),
                vault.currentAllocBps(address(nvda)),
                uint256(3_500)
            )
        );
        vm.prank(AGENT);
        vault.executeAgentRebalance(t2, b2, bytes32(uint256(2)), "buy the dip (must be blocked)");

        (address[] memory t3, uint256[] memory b3) = _targets(0, 3_000, 0, 0);
        vm.prank(AGENT);
        vault.executeAgentRebalance(t3, b3, bytes32(uint256(3)), "de-risk: exit crashed name");
        assertEq(vault.currentAllocBps(address(nvda)), 0, "nvda should be fully exited");
    }

    function testSmallDipDoesNotTripBreaker() public {
        vault.setPolicy(4_000, 800, 3_600, 0);
        _deposit(1_000e6);
        (address[] memory tokens, uint256[] memory bps) = _targets(3_000, 0, 0, 0);
        vm.prank(AGENT);
        vault.executeAgentRebalance(tokens, bps, bytes32(uint256(1)), "initial");
        oracle.applyScenario(address(nvda), -500, "SMALL_DIP"); // -5% < 8%
        assertTrue(!vault.breakerBreached(address(nvda)), "breaker must not trip on -5%");
    }

    function testAdminOwnerOnly() public {
        vm.prank(STRANGER);
        vm.expectRevert(AgenticStockVault.NotOwner.selector);
        vault.setAgent(STRANGER);
        vm.prank(STRANGER);
        vm.expectRevert(AgenticStockVault.NotOwner.selector);
        vault.setPolicy(5_000, 800, 3_600, 0);
    }
}
