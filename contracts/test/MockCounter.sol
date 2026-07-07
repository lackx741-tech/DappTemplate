// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

/// @dev Simple counter used as a call target in tests.
contract MockCounter {
    uint256 public count;

    function increment() external {
        ++count;
    }

    function reset() external {
        count = 0;
    }
}
