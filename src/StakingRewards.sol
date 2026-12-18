//SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

contract StakingRewards {
    using SafeERC20 for IERC20;

    uint256 private constant PRECISION = 1e18;

    IERC20 public immutable i_stakingToken;
    IERC20 public immutable i_rewardToken;

    uint256 public s_totalStaked;
    uint256 public s_rewardRate;
    uint256 public s_finishAt;
    uint256 public s_updatedAt;
    uint256 public s_rewardPerTokenStored;
    address public immutable i_rewardDistributor;

    mapping(address => uint256) public s_stakedBalance;
    mapping(address => uint256) public s_userRewardPerTokenPaid;
    mapping(address => uint256) public s_rewards;

    event Staked(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event RewardPaid(address indexed user, uint256 amount);

    modifier updateReward(address account) {
        s_rewardPerTokenStored = rewardPerToken();
        s_updatedAt = lastTimeRewardApplicable();

        if (account != address(0)) {
            s_rewards[account] = earned(account);
            s_userRewardPerTokenPaid[account] = s_rewardPerTokenStored;
        }
        _;
    }

    constructor(address stakingToken, address rewardToken) {
        require(stakingToken != address(0), "Invalid staking token");
        require(rewardToken != address(0), "Invalid reward token");
        require(stakingToken != rewardToken, "Token must differ");

        i_stakingToken = IERC20(stakingToken);
        i_rewardToken = IERC20(rewardToken);
        i_rewardDistributor = msg.sender;
    }

    function stake(uint256 amount) external updateReward(msg.sender) {
        require(amount > 0, "Amount must be greater than zero");

        s_totalStaked += amount;
        s_stakedBalance[msg.sender] += amount;
        i_stakingToken.safeTransferFrom(msg.sender, address(this), amount);

        emit Staked(msg.sender, amount);
    }

    function withdraw(uint256 amount) external updateReward(msg.sender) {
        require(amount > 0, "Amount must be greater than zero");
        require(s_stakedBalance[msg.sender] >= amount, "Insufficient stake");

        s_totalStaked -= amount;
        s_stakedBalance[msg.sender] -= amount;
        i_stakingToken.safeTransfer(msg.sender, amount);

        emit Withdrawn(msg.sender, amount);
    }

    function lastTimeRewardApplicable() public view returns (uint256) {
        if (block.timestamp < s_finishAt) {
            return block.timestamp;
        }

        return s_finishAt;
    }

    function rewardPerToken() public view returns (uint256) {
        if (s_totalStaked == 0) {
            return s_rewardPerTokenStored;
        }

        uint256 elapsed = lastTimeRewardApplicable() - s_updatedAt;
        uint256 reward = s_rewardRate * elapsed;

        return
            s_rewardPerTokenStored +
            Math.mulDiv(reward, PRECISION, s_totalStaked);
    }

    function earned(address account) public view returns (uint256) {
        uint256 delta = rewardPerToken() - s_userRewardPerTokenPaid[account];
        uint256 newReward = Math.mulDiv(
            s_stakedBalance[account],
            delta,
            PRECISION
        );

        return s_rewards[account] + newReward;
    }

    function getReward() external updateReward(msg.sender) {
        uint256 reward = s_rewards[msg.sender];

        if (reward > 0) {
            s_rewards[msg.sender] = 0;
            i_rewardToken.safeTransfer(msg.sender, reward);

            emit RewardPaid(msg.sender, reward);
        }
    }

    function notifyRewardAmount(
        uint256 amount,
        uint256 duration
    ) external updateReward(address(0)) {
        require(msg.sender == i_rewardDistributor, "Not reward distributor");
        require(duration > 0, "Invalid duration");
        require(amount > 0, "Invalid amount");

        uint256 remainingReward;
        if (block.timestamp < s_finishAt) {
            uint256 remainingTime = s_finishAt - block.timestamp;
            remainingReward = s_rewardRate * remainingTime;
        }

        uint256 rate = (remainingReward + amount) / duration;

        require(rate > 0, "Reward rate too low");
        s_rewardRate = rate;
        s_updatedAt = block.timestamp;
        s_finishAt = block.timestamp + duration;

        i_rewardToken.safeTransferFrom(
            i_rewardDistributor,
            address(this),
            amount
        );
    }
}
