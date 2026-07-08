// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Call} from "../common/Types.sol";

/// @title CallLib
/// @notice Low-level helpers for making calls and delegatecalls from the
///         orchestrator / executor context.
library CallLib {
    // -------------------------------------------------------------------------
    // Errors
    // -------------------------------------------------------------------------

    error CallFailed(address target, bytes returnData);
    error DelegateCallFailed(address target, bytes returnData);
    error StaticCallFailed(address target, bytes returnData);

    // -------------------------------------------------------------------------
    // Call helpers
    // -------------------------------------------------------------------------

    /// @notice Execute a regular call.  Reverts with CallFailed on failure.
    function call(
        address target,
        uint256 value,
        bytes memory data
    ) internal returns (bytes memory result) {
        bool success;
        (success, result) = target.call{value: value}(data);
        if (!success) revert CallFailed(target, result);
    }

    /// @notice Execute a delegatecall.  Reverts with DelegateCallFailed on
    ///         failure.
    function delegateCall(address target, bytes memory data)
        internal
        returns (bytes memory result)
    {
        bool success;
        (success, result) = target.delegatecall(data);
        if (!success) revert DelegateCallFailed(target, result);
    }

    /// @notice Execute a batch of calls sequentially.  Reverts on the first
    ///         failure, propagating the revert reason.
    function callBatch(Call[] calldata calls)
        internal
        returns (bytes[] memory results)
    {
        results = new bytes[](calls.length);
        for (uint256 i; i < calls.length; ++i) {
            results[i] = call(calls[i].target, calls[i].value, calls[i].data);
        }
    }

    /// @notice Bubble up a revert reason returned in raw bytes.
    function revertWith(bytes memory reason) internal pure {
        // solhint-disable-next-line no-inline-assembly
        assembly {
            revert(add(reason, 0x20), mload(reason))
        }
    }
}
