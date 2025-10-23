// SPDX-License-Identifier: MIT
// Compatible with OpenZeppelin Contracts ^5.4.0
pragma solidity ^0.8.28;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title 流动性挖矿平台奖励代币
 * @author cac2020
 * @notice 奖励代币
 */
contract Nemo is ERC20, Ownable {
    /**
     * @notice 铸造1千万个代币
     * @dev 创建合约时，将代币总量 mint 给合约所有者
     * @param initialOwner 合约所有者
     */
    constructor(
        address initialOwner
    ) ERC20("Nemo", "NMC") Ownable(initialOwner) {
        //铸造1千万个代币
        _mint(initialOwner, 100_000 * 10 ** decimals());
    }
}
