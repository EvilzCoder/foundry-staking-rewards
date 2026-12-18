// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Script} from "forge-std/Script.sol";
import {OurToken} from "../src/OurToken.sol";
import {RewardToken} from "../src/RewardToken.sol";
import {StakingRewards} from "../src/StakingRewards.sol";

contract DeployStakingRewards is Script {
    uint256 private constant OTK_SUPPLY = 1_000e18;
    uint256 private constant RWD_SUPPLY = 1_400e18;

    function run()
        external
        returns (OurToken otk, RewardToken rwd, StakingRewards pool)
    {
        address deployer = msg.sender;
        vm.startBroadcast(deployer);

        otk = new OurToken(OTK_SUPPLY);
        rwd = new RewardToken(deployer, RWD_SUPPLY);
        pool = new StakingRewards(address(otk), address(rwd));
        vm.stopBroadcast();
    }
}
