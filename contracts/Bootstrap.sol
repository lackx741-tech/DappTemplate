// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IOrchestrator} from "./interfaces/IOrchestrator.sol";

/// @title Bootstrap
/// @notice One-shot helper for initialising an EIP-7702 delegated EOA.
///
/// ── How EIP-7702 bootstrap works ─────────────────────────────────────────────
///
///  1. The EOA signs an EIP-7702 authorisation tuple pointing to the deployed
///     Orchestrator address.  This sets `account.code = orchestratorAddress`
///     for the duration (or permanently, depending on the tx type).
///
///  2. In the same transaction the EOA (or a relayer) calls:
///
///         Bootstrap(bootstrapAddress).bootstrap(
///             account,
///             owner,
///             validators, validatorData,
///             executors,  executorData
///         );
///
///     `account` is the EOA's address.  The call targets the EOA, which now
///     runs Orchestrator bytecode, and invokes `initialize()` on it.
///
///  3. After this call the EOA is a fully-functional modular smart account.
///
/// ── Security note ─────────────────────────────────────────────────────────────
///  Bootstrap does NOT persist any state of its own — it is merely a call
///  helper that constructs the correct calldata and forwards it.  The
///  Orchestrator's `initialize` is idempotent-safe: it reverts if the account
///  is already initialised.
///
contract Bootstrap {
    // ─────────────────────────────────────────────────────────────────────────
    // Events
    // ─────────────────────────────────────────────────────────────────────────

    event Bootstrapped(address indexed account, address indexed owner);

    // ─────────────────────────────────────────────────────────────────────────
    // Errors
    // ─────────────────────────────────────────────────────────────────────────

    error ZeroAddress();
    error BootstrapFailed(bytes returnData);

    // ─────────────────────────────────────────────────────────────────────────
    // Core
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Initialise `account` as a modular smart account backed by the
    ///         Orchestrator it has already delegated to.
    ///
    /// @param account      The EOA address (must have already set its code
    ///                     pointer to an Orchestrator via EIP-7702).
    /// @param owner        Owner address forwarded to the first validator
    ///                     module (encoded as abi.encode(owner) in
    ///                     validatorData[0] for ECDSAValidator).
    /// @param validators   Validator module addresses to install.
    /// @param validatorData Init-data for each validator (same index).
    /// @param executors    Executor module addresses to install.
    /// @param executorData Init-data for each executor (same index).
    function bootstrap(
        address account,
        address owner,
        address[] calldata validators,
        bytes[] calldata validatorData,
        address[] calldata executors,
        bytes[] calldata executorData
    ) external {
        if (account == address(0) || owner == address(0)) revert ZeroAddress();

        // Call initialize() on the account.  Because the account's code is
        // now the Orchestrator (via EIP-7702 delegation), this invokes
        // Orchestrator.initialize in the EOA's storage context.
        (bool success, bytes memory ret) = account.call(
            abi.encodeCall(
                IOrchestrator.initialize,
                (owner, validators, validatorData, executors, executorData)
            )
        );
        if (!success) revert BootstrapFailed(ret);

        emit Bootstrapped(account, owner);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Convenience: encode owner for ECDSAValidator.onInstall
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Returns the ABI-encoded init-data expected by ECDSAValidator.
    function encodeOwnerInitData(address owner)
        external
        pure
        returns (bytes memory)
    {
        return abi.encode(owner);
    }
}
