// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IModule} from "./IModule.sol";
import {Call} from "../common/Types.sol";

/// @title IExecutor
/// @notice Interface for executor modules that can trigger calls on behalf of
///         the account.  The orchestrator exposes execution entry-points;
///         executor modules may add higher-level execution abstractions (e.g.
///         batching, scheduling, or spending limits) by routing through those
///         entry-points via delegatecall.
interface IExecutor is IModule {
    /// @notice Execute a batch of calls from the account context.
    ///         Called via delegatecall from the orchestrator, so msg.sender and
    ///         storage are the account's own.
    /// @param calls Array of calls to execute.
    /// @return results Return data from each call.
    function executeBatch(Call[] calldata calls) external payable returns (bytes[] memory results);
}
