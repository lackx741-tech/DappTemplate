// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Call} from "../common/Types.sol";

/// @title IOrchestrator
/// @notice External interface exposed by the Orchestrator — the EIP-7702
///         implementation contract that EOAs delegate their code to.
interface IOrchestrator {
    // -------------------------------------------------------------------------
    // Events
    // -------------------------------------------------------------------------

    event ModuleInstalled(uint256 indexed moduleType, address indexed module);
    event ModuleUninstalled(uint256 indexed moduleType, address indexed module);
    event FallbackHandlerSet(bytes4 indexed selector, address indexed module);
    event Executed(address indexed target, uint256 value, bytes data);

    // -------------------------------------------------------------------------
    // Errors
    // -------------------------------------------------------------------------

    error AlreadyInitialized();
    error NotInitialized();
    error Unauthorized();
    error ModuleAlreadyInstalled(address module);
    error ModuleNotInstalled(address module);
    error InvalidModuleType(uint256 moduleType);
    error ModuleTypeMismatch(uint256 expected, uint256 provided);
    error ExecutionFailed(address target, bytes returnData);
    error NoFallbackHandler(bytes4 selector);
    error SelfCallForbidden();

    // -------------------------------------------------------------------------
    // Initialisation (called once after EIP-7702 delegation)
    // -------------------------------------------------------------------------

    /// @notice Bootstrap the account.  Must be called exactly once.
    /// @param owner   Initial owner (stored by ECDSAValidator).
    /// @param validators   Validator module addresses to install.
    /// @param validatorData Init data for each validator (same-index).
    /// @param executors    Executor module addresses to install.
    /// @param executorData Init data for each executor (same-index).
    function initialize(
        address owner,
        address[] calldata validators,
        bytes[] calldata validatorData,
        address[] calldata executors,
        bytes[] calldata executorData
    ) external;

    // -------------------------------------------------------------------------
    // Module management
    // -------------------------------------------------------------------------

    function installModule(
        uint256 moduleType,
        address module,
        bytes calldata initData
    ) external;

    function uninstallModule(
        uint256 moduleType,
        address module,
        bytes calldata deinitData
    ) external;

    function setFallbackHandler(bytes4 selector, address module) external;

    // -------------------------------------------------------------------------
    // Execution
    // -------------------------------------------------------------------------

    function execute(
        address target,
        uint256 value,
        bytes calldata data
    ) external payable returns (bytes memory);

    function executeBatch(Call[] calldata calls)
        external
        payable
        returns (bytes[] memory);

    // -------------------------------------------------------------------------
    // Views
    // -------------------------------------------------------------------------

    function isModuleInstalled(uint256 moduleType, address module)
        external
        view
        returns (bool);

    function isInitialized() external view returns (bool);
}
