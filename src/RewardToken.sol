//SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract RewardToken is ERC20 {
    constructor(
        address treasury,
        uint256 initialSupply
    ) ERC20("Reward Token", "RWD") {
        _mint(treasury, initialSupply);
    }
}
