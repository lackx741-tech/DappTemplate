// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

/// @notice A single call to be executed.
struct Call {
    address target;
    uint256 value;
    bytes data;
}

/// @notice Module type identifiers (ERC-7579-inspired).
library ModuleType {
    /// @dev Validates signatures / user operations.
    uint256 internal constant VALIDATOR = 1;
    /// @dev Executes calls on behalf of the account.
    uint256 internal constant EXECUTOR = 2;
    /// @dev Handles unknown selectors routed through the fallback.
    uint256 internal constant FALLBACK = 3;
    /// @dev Runs pre- and post-execution checks.
    uint256 internal constant HOOK = 4;
}

/// @notice Execution mode for the orchestrator.
enum ExecMode {
    Single,  // single call
    Batch,   // array of Call structs
    DelegateSingle // single delegatecall (advanced)
}
