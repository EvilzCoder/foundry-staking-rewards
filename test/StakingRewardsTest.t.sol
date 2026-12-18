// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Test} from "forge-std/Test.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {DeployStakingRewards} from "../script/DeployStakingRewards.s.sol";
import {OurToken} from "../src/OurToken.sol";
import {RewardToken} from "../src/RewardToken.sol";
import {StakingRewards} from "../src/StakingRewards.sol";

contract StakingRewardsTest is Test {
    OurToken private otk;
    RewardToken private rwd;
    StakingRewards private pool;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    function setUp() external {
        DeployStakingRewards deployer = new DeployStakingRewards();
        (otk, rwd, pool) = deployer.run();
        otk.transfer(alice, 100e18);
        otk.transfer(bob, 100e18);
    }

    function testAliceCanStake10OTK() external {
        uint256 amount = 10e18;
        vm.startPrank(alice);
        otk.approve(address(pool), amount);
        pool.stake(amount);
        vm.stopPrank();

        assertEq(otk.balanceOf(alice), 90e18);
        assertEq(otk.balanceOf(address(pool)), 10e18);
        assertEq(pool.s_stakedBalance(alice), 10e18);
        assertEq(pool.s_totalStaked(), 10e18);
    }

    function testAliceCanWithdraw4OTK() external {
        uint256 stakeAmount = 10e18;
        uint256 withdrawAmount = 4e18;

        _stake(alice, stakeAmount);
        vm.prank(alice);
        pool.withdraw(withdrawAmount);

        assertEq(otk.balanceOf(alice), 94e18);
        assertEq(otk.balanceOf(address(pool)), 6e18);
        assertEq(pool.s_stakedBalance(alice), 6e18);
        assertEq(pool.s_totalStaked(), 6e18);
    }

    function testAliceCannotWithdraw15OTKWhenSheOnlyStaked10() external {
        _stake(alice, 10e18);
        _stake(bob, 10e18);

        // The pool has enough OTK, but Alice can withdraw only her own share.
        vm.prank(alice);
        vm.expectRevert("Insufficient stake");
        pool.withdraw(15e18);

        assertEq(otk.balanceOf(alice), 90e18);
        assertEq(otk.balanceOf(address(pool)), 20e18);
        assertEq(pool.s_stakedBalance(alice), 10e18);
        assertEq(pool.s_stakedBalance(bob), 10e18);
        assertEq(pool.s_totalStaked(), 20e18);
    }

    function testAliceCanRetryAfterApprovingThePool() external {
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, address(pool), 0, 10e18)
        );
        pool.stake(10e18);
        assertEq(otk.balanceOf(alice), 100e18);
        assertEq(pool.s_stakedBalance(alice), 0);

        _stake(alice, 10e18);
        assertEq(otk.balanceOf(alice), 90e18);
        assertEq(pool.s_stakedBalance(alice), 10e18);
    }

    function testApprovalCannotLetAliceStakeMoreThanSheOwns() external {
        vm.startPrank(alice);
        otk.approve(address(pool), 120e18);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, 100e18, 120e18));
        pool.stake(120e18);
        vm.stopPrank();

        assertEq(otk.balanceOf(alice), 100e18);
        assertEq(otk.balanceOf(address(pool)), 0);
        assertEq(pool.s_stakedBalance(alice), 0);
        assertEq(pool.s_totalStaked(), 0);
    }

    function testAliceCanClaimAfterWithdrawingHerEntireStake() external {
        _stake(alice, 10e18);
        _fundRewards(40e18, 20 seconds);
        skip(10 seconds);

        vm.prank(alice);
        pool.withdraw(10e18);
        assertEq(otk.balanceOf(alice), 100e18);
        assertEq(pool.s_stakedBalance(alice), 0);
        assertEq(pool.earned(alice), 20e18);
        assertEq(rwd.balanceOf(alice), 0);

        skip(10 seconds);
        _claim(alice);
        assertEq(rwd.balanceOf(alice), 20e18);
        assertEq(pool.earned(alice), 0);
    }

    function testBobOnlySharesRewardsAfterHeJoins() external {
        _stake(alice, 10e18);
        _fundRewards(40e18, 20 seconds);

        // Alice earns the first 20 RWD alone.
        skip(10 seconds);
        _stake(bob, 10e18);
        assertEq(pool.earned(alice), 20e18);
        assertEq(pool.earned(bob), 0);

        // They split the remaining 20 RWD equally.
        skip(10 seconds);
        _claim(alice);
        _claim(bob);
        assertEq(rwd.balanceOf(alice), 30e18);
        assertEq(rwd.balanceOf(bob), 10e18);
        assertEq(rwd.balanceOf(address(pool)), 0);
    }

    function testPartialWithdrawalOnlyChangesFutureRewardShares() external {
        _stake(alice, 10e18);
        _stake(bob, 10e18);
        _fundRewards(80e18, 40 seconds);

        skip(10 seconds);
        vm.prank(bob);
        pool.withdraw(5e18);
        assertEq(pool.earned(bob), 10e18);

        // Alice has twice Bob's stake, so she earns 40 of the next 60 RWD.
        skip(30 seconds);
        _claim(alice);
        _claim(bob);
        assertEq(rwd.balanceOf(alice), 50e18);
        assertEq(rwd.balanceOf(bob), 30e18);
    }

    function testAliceCanOnlyClaimNewRewardsUpToTheDeadline() external {
        _stake(alice, 10e18);
        _fundRewards(40e18, 20 seconds);

        skip(5 seconds);
        _claim(alice);
        assertEq(rwd.balanceOf(alice), 10e18);
        _claim(alice);
        assertEq(rwd.balanceOf(alice), 10e18);

        skip(1 days);
        assertEq(pool.earned(alice), 30e18);
        _claim(alice);
        assertEq(rwd.balanceOf(alice), 40e18);
        assertEq(pool.earned(alice), 0);
    }

    function testAliceCannotClaimRewardsFromWhenThePoolWasEmpty() external {
        _fundRewards(40e18, 20 seconds);
        skip(10 seconds);
        _stake(alice, 10e18);

        skip(10 seconds);
        _claim(alice);
        assertEq(rwd.balanceOf(alice), 20e18);
        assertEq(rwd.balanceOf(address(pool)), 20e18);
    }

    function testDistributorCanTopUpWithoutChangingWhatAliceAlreadyEarned() external {
        _stake(alice, 10e18);
        _fundRewards(1_000e18, 100 seconds);
        skip(40 seconds);
        assertEq(pool.earned(alice), 400e18);

        // 600 RWD left plus 400 RWD added over 80 seconds pays 12.5 RWD per second.
        _fundRewards(400e18, 80 seconds);
        assertEq(pool.earned(alice), 400e18);
        skip(10 seconds);
        _claim(alice);
        assertEq(rwd.balanceOf(alice), 525e18);

        skip(70 seconds);
        _claim(alice);
        assertEq(rwd.balanceOf(alice), 1_400e18);
        assertEq(rwd.balanceOf(address(pool)), 0);
    }

    function testAliceCannotUseHerRewardsToChangeTheRewardPeriod() external {
        _stake(alice, 10e18);
        _fundRewards(40e18, 20 seconds);
        skip(5 seconds);
        _claim(alice);

        vm.startPrank(alice);
        rwd.approve(address(pool), 10e18);
        vm.expectRevert("Not reward distributor");
        pool.notifyRewardAmount(10e18, 100 seconds);
        vm.stopPrank();

        assertEq(rwd.balanceOf(alice), 10e18);
        skip(15 seconds);
        assertEq(pool.earned(alice), 30e18);
    }

    function _stake(address user, uint256 amount) private {
        vm.startPrank(user);
        otk.approve(address(pool), amount);
        pool.stake(amount);
        vm.stopPrank();
    }

    function _claim(address user) private {
        vm.prank(user);
        pool.getReward();
    }

    function _fundRewards(uint256 amount, uint256 duration) private {
        // This test contract called deployer.run(), so it is the reward distributor.
        rwd.approve(address(pool), amount);
        pool.notifyRewardAmount(amount, duration);
    }
}
