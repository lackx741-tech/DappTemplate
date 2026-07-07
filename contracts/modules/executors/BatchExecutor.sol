// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {BaseModule} from "../BaseModule.sol";
import {IModule} from "../../interfaces/IModule.sol";
import {IExecutor} from "../../interfaces/IExecutor.sol";
import {CallLib} from "../../libraries/CallLib.sol";
import {Call, ModuleType} from "../../common/Types.sol";

/// @title BatchExecutor
/// @notice Executor module that provides atomic batch-call execution.
///
///         Invoked via delegatecall from the Orchestrator, so all calls are
///         sent with the account's address as msg.sender and have full access
///         to the account's ETH balance.
///
///         Any sub-call failure causes the entire batch to revert.
///
contract BatchExecutor is BaseModule, IExecutor {
    // ─────────────────────────────────────────────────────────────────────────
    // IModule
    // ─────────────────────────────────────────────────────────────────────────

    function isModuleType(uint256 moduleTypeId)
        public
        pure
        override(BaseModule, IModule)
        returns (bool)
    {
        return moduleTypeId == ModuleType.EXECUTOR;
    }

    // No per-account state needed — override hooks are intentionally empty.

    // ─────────────────────────────────────────────────────────────────────────
    // IExecutor
    // ─────────────────────────────────────────────────────────────────────────

    /// @inheritdoc IExecutor
    /// @dev Called via delegatecall.  msg.sender is the original external
    ///      caller; address(this) is the account.  All sub-calls are made
    ///      from the account's context.
    function executeBatch(Call[] calldata calls)
        external
        payable
        override
        onlyFromAccount
        returns (bytes[] memory results)
    {
        results = new bytes[](calls.length);
        for (uint256 i; i < calls.length; ++i) {
            results[i] = CallLib.call(
                calls[i].target,
                calls[i].value,
                calls[i].data
            );
        }
    }
}
