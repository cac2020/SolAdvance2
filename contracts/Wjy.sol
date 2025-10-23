// SPDX-License-Identifier: MIT
// Compatible with OpenZeppelin Contracts ^5.4.0
pragma solidity ^0.8.28;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title 用于质押的erc20代币
 * @author cac2020
 * @notice 质押代币
 */
contract Wjy is ERC20, Ownable {
    constructor(
        address initialOwner
    ) ERC20("Wjy", "WJY") Ownable(initialOwner) {
        //铸造1亿个代币
        _mint(initialOwner, 100_000 * 10 ** decimals());
    }
}
