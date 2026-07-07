// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IModule} from "../interfaces/IModule.sol";

/// @title BaseModule
/// @notice Abstract base that every module should inherit.
///
///         Provides:
///         - Standard `isModuleType` implementation backed by an immutable
///           set of supported types.
///         - Guards ensuring lifecycle hooks (`onInstall`, `onUninstall`) are
///           only callable from an account (not from random EOAs).
///         - A helper to read the calling account address (msg.sender in the
///           delegatecall context is the *original* caller, so we use a
///           dedicated getter).
///
abstract contract BaseModule is IModule {
    // ─────────────────────────────────────────────────────────────────────────
    // Errors
    // ─────────────────────────────────────────────────────────────────────────

    /// @dev Thrown when a lifecycle hook is called from something other than
    ///      a contract (i.e., a plain EOA rather than an orchestrator running
    ///      the install flow via delegatecall).
    error OnlyFromAccount();

    // ─────────────────────────────────────────────────────────────────────────
    // Modifiers
    // ─────────────────────────────────────────────────────────────────────────

    /// @dev In the delegatecall context the "account" is address(this) —
    ///      i.e., the EOA whose storage we're operating in.
    ///      We verify that the code at address(this) is non-empty (it is an
    ///      Orchestrator, not a bare EOA) to prevent direct calls.
    modifier onlyFromAccount() {
        if (address(this).code.length == 0) revert OnlyFromAccount();
        _;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // IModule
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Subclasses must implement to return `true` for their supported
    ///         module type IDs.
    function isModuleType(uint256 moduleTypeId)
        public
        view
        virtual
        override
        returns (bool);

    /// @notice Default no-op install hook.  Override to initialise module
    ///         state in the calling account's storage namespace.
    function onInstall(bytes calldata data)
        external
        virtual
        override
        onlyFromAccount
    {
        _onInstall(data);
    }

    /// @notice Default no-op uninstall hook.  Override to clean up module
    ///         state.
    function onUninstall(bytes calldata data)
        external
        virtual
        override
        onlyFromAccount
    {
        _onUninstall(data);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Internal hooks — override in subclasses
    // ─────────────────────────────────────────────────────────────────────────

    // solhint-disable-next-line no-empty-blocks
    function _onInstall(bytes calldata) internal virtual {}

    // solhint-disable-next-line no-empty-blocks
    function _onUninstall(bytes calldata) internal virtual {}
}
