// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

// This is considered an Exogenous, Decentralized, Anchored (pegged), Crypto Collateralized low volatility coin

// Layout of Contract:
// version
// imports
// interfaces, libraries, contracts
// errors
// Type declarations
// State variables
// Events
// Modifiers
// Functions

// Layout of Functions:
// constructor
// receive function (if exists)
// fallback function (if exists)
// external
// public
// internal
// private
// view & pure functions

import {ERC20Burnable, ERC20} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/*
 * @title: Decentralised Stable Coin
 * @author :Divya Chaudhary
 * Collateral:Exogenous(ETH AND BTC)
 * Minting:Algorithmic
 * Pegged to: USD
 * 
 * this is the contract meant to be governed by dsc engine.This contract is just the erc20 token implementation of our stable coin system
   
   
*/

contract DecentralizedStableCoin is ERC20Burnable, Ownable {
    error DecentralisedStableCoin__MustBeMoreThanZero();
    error DecentralisedStableCoin__BurnAmountExceedsBalance();
    error DecentralisedStableCoin__NotZeroAddress();

    constructor(address initialOwner) ERC20("Decentralised Stable Coin", "DSC") Ownable(initialOwner) {}

    function burn(uint256 amount) public override onlyOwner {
        if (amount <= 0) {
            revert DecentralisedStableCoin__MustBeMoreThanZero();
        }
        if (balanceOf(msg.sender) < amount) {
            revert DecentralisedStableCoin__BurnAmountExceedsBalance();
        }
        super.burn(amount);
    }

    function mint(address _to, uint256 amount) external onlyOwner returns (bool) {
        if (_to == address(0)) {
            revert DecentralisedStableCoin__NotZeroAddress();
        }
        if (amount <= 0) {
            revert DecentralisedStableCoin__MustBeMoreThanZero();
        }
        _mint(_to, amount);
        return true;
    }
}
