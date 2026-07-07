// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IModule} from "./IModule.sol";

/// @title IHook
/// @notice Interface for hook modules that run before and after execution.
///         Like executors, hooks are invoked via delegatecall so they share
///         the account's storage context.
interface IHook is IModule {
    /// @notice Run before execution.  May revert to block the operation.
    /// @param msgSender Original caller of the orchestrator entry-point.
    /// @param value     Native-token value forwarded.
    /// @param data      Calldata of the outer call.
    /// @return hookData Opaque context forwarded to postCheck.
    function preCheck(
        address msgSender,
        uint256 value,
        bytes calldata data
    ) external returns (bytes memory hookData);

    /// @notice Run after execution.  May revert to undo the operation.
    /// @param hookData The opaque context returned by preCheck.
    function postCheck(bytes calldata hookData) external;
}
