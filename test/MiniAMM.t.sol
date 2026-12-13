// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MiniAMM} from "../src/MiniAMM.sol";
import {MockToken} from "../src/MockToken.sol";

contract MiniAMMTest is Test {
    MiniAMM amm;
    MockToken a;
    MockToken b;
    address bob = address(0xB0B);

    function setUp() public {
        a = new MockToken("Token A", "TKA");
        b = new MockToken("Token B", "TKB");
        amm = new MiniAMM(a, b);
        a.approve(address(amm), type(uint256).max);
        b.approve(address(amm), type(uint256).max);
    }

    function seed() internal { amm.addLiquidity(10_000, 10_000, 9_000); }

    function testQuote() public { assertEq(amm.quote(100, 1000, 2000), 200); }
    function testQuoteZero() public {
        vm.expectRevert(); amm.quote(0, 1000, 1000);
    }
    function testOutput90() public { assertEq(amm.getAmountOut(100, 1000, 1000), 90); }
    function testOutputZeroRounding() public { assertEq(amm.getAmountOut(1, 1000, 1000), 0); }
    function testOutputUnequal() public { assertEq(amm.getAmountOut(100_000, 1_000_000, 4_000_000), 362_644); }
    function testOutputLarge() public { assertEq(amm.getAmountOut(10_000, 10_000, 10_000), 4_992); }
    function testOutputEmptyReserve() public { vm.expectRevert(); amm.getAmountOut(100, 0, 1000); }
    function testFirstLiquidity() public {
        (uint256 x, uint256 y, uint256 shares) = amm.addLiquidity(10_000, 10_000, 9000);
        assertEq(x, 10_000); assertEq(y, 10_000); assertEq(shares, 9000);
        assertEq(amm.balanceOf(amm.DEAD()), 1000);
        assertEq(amm.balanceOf(address(this)), 9000);
        assertEq(amm.totalSupply(), 10_000);
        assertEq(amm.reserveA(), 10_000); assertEq(amm.reserveB(), 10_000);
    }
    function testProportionalDeposit() public {
        seed();
        (uint256 x, uint256 y, uint256 shares) = amm.addLiquidity(2000, 2000, 2000);
        assertEq(x, 2000); assertEq(y, 2000); assertEq(shares, 2000);
    }
    function testExcessBNotTaken() public {
        seed(); uint256 beforeB = b.balanceOf(address(this));
        (uint256 x, uint256 y, uint256 shares) = amm.addLiquidity(2000, 3000, 2000);
        assertEq(x, 2000); assertEq(y, 2000); assertEq(shares, 2000);
        assertEq(beforeB - b.balanceOf(address(this)), 2000);
    }
    function testExcessANotTaken() public {
        seed(); uint256 beforeA = a.balanceOf(address(this));
        (uint256 x, uint256 y,) = amm.addLiquidity(3000, 2000, 2000);
        assertEq(x, 2000); assertEq(y, 2000);
        assertEq(beforeA - a.balanceOf(address(this)), 2000);
    }
    function testFirstDepositTooSmall() public {
        vm.expectRevert(); amm.addLiquidity(1000, 1000, 0);
    }
    function testMinimumShares() public {
        vm.expectRevert(); amm.addLiquidity(10_000, 10_000, 9001);
        assertEq(amm.totalSupply(), 0);
    }
    function testRemovePartial() public {
        seed(); (uint256 x, uint256 y) = amm.removeLiquidity(2000, 2000, 2000);
        assertEq(x, 2000); assertEq(y, 2000);
        assertEq(amm.reserveA(), 8000); assertEq(amm.reserveB(), 8000);
    }
    function testRemoveLastProvider() public {
        seed(); amm.removeLiquidity(9000, 9000, 9000);
        assertEq(amm.totalSupply(), 1000);
        assertEq(amm.reserveA(), 1000); assertEq(amm.reserveB(), 1000);
        assertEq(amm.balanceOf(address(this)), 0);
    }
    function testRemoveSlippage() public {
        seed(); vm.expectRevert(); amm.removeLiquidity(2000, 2001, 2000);
    }
    function testSwapAToB() public {
        seed(); uint256 beforeB = b.balanceOf(bob);
        assertEq(amm.swap(a, 1000, 906, bob), 906);
        assertEq(b.balanceOf(bob) - beforeB, 906);
        assertEq(amm.reserveA(), 11_000); assertEq(amm.reserveB(), 9094);
    }
    function testSwapBToA() public {
        seed(); uint256 beforeA = a.balanceOf(bob);
        assertEq(amm.swap(b, 1000, 906, bob), 906);
        assertEq(a.balanceOf(bob) - beforeA, 906);
        assertEq(amm.reserveA(), 9094); assertEq(amm.reserveB(), 11_000);
    }
    function testSwapSlippage() public {
        seed(); vm.expectRevert(); amm.swap(a, 1000, 907, bob);
        assertEq(amm.reserveA(), 10_000);
    }
    function testSwapNoApproval() public {
        seed(); a.approve(address(amm), 0);
        vm.expectRevert(); amm.swap(a, 1000, 0, bob);
        assertEq(amm.reserveA(), 10_000);
    }
    function testDonationDoesNotChangeReserves() public {
        seed(); a.transfer(address(amm), 1000);
        assertEq(amm.reserveA(), 10_000);
        assertEq(amm.swap(a, 1000, 906, bob), 906);
    }
    function testGetAmountIn() public { assertEq(amm.getAmountIn(90, 1000, 1000), 100); }
    function testSync() public {
        seed(); a.transfer(address(amm), 1000); amm.sync();
        assertEq(amm.reserveA(), 11_000);
    }
    function testSkim() public {
        seed(); b.transfer(address(amm), 1000); amm.skim(bob);
        assertEq(b.balanceOf(bob), 1000); assertEq(amm.reserveB(), 10_000);
    }
    function testFuzz_OutputBelowReserve(uint96 input, uint96 x, uint96 y) public {
        uint256 amountIn = bound(uint256(input), 1, type(uint96).max);
        uint256 reserveIn = bound(uint256(x), 1, type(uint96).max);
        uint256 reserveOut = bound(uint256(y), 1, type(uint96).max);
        assertLt(amm.getAmountOut(amountIn, reserveIn, reserveOut), reserveOut);
    }
}

contract SwapHandler is Test {
    MiniAMM immutable amm;
    IERC20 immutable a;
    IERC20 immutable b;
    bool public violated;
    uint256 public successfulSwaps;

    constructor(MiniAMM pool, IERC20 tokenA, IERC20 tokenB) {
        amm = pool; a = tokenA; b = tokenB;
        a.approve(address(amm), type(uint256).max);
        b.approve(address(amm), type(uint256).max);
    }

    function trade(bool aToB, uint256 input) external {
        IERC20 token = aToB ? a : b;
        uint256 cap = token.balanceOf(address(this));
        if (cap == 0) return;
        if (cap > 10_000) cap = 10_000;
        uint256 amount = bound(input, 1, cap);
        uint256 x = amm.reserveA(); uint256 y = amm.reserveB();
        if (amm.getAmountOut(amount, aToB ? x : y, aToB ? y : x) == 0) return;
        amm.swap(token, amount, 1, address(this));
        if (amm.reserveA() * amm.reserveB() < x * y) violated = true;
        successfulSwaps++;
    }
}

contract MiniAMMInvariantTest is StdInvariant, Test {
    MiniAMM amm;
    SwapHandler handler;
    uint256 initialK;

    function setUp() public {
        MockToken a = new MockToken("Token A", "TKA");
        MockToken b = new MockToken("Token B", "TKB");
        amm = new MiniAMM(a, b);
        a.approve(address(amm), type(uint256).max);
        b.approve(address(amm), type(uint256).max);
        amm.addLiquidity(1_000_000, 1_000_000, 0);
        initialK = amm.reserveA() * amm.reserveB();
        handler = new SwapHandler(amm, a, b);
        a.transfer(address(handler), 10_000_000);
        b.transfer(address(handler), 10_000_000);
        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = SwapHandler.trade.selector;
        targetContract(address(handler));
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
    }
    function invariant_KNeverDecreasesDuringSwaps() public {
        assertFalse(handler.violated());
        assertGe(amm.reserveA() * amm.reserveB(), initialK);
    }
}
