// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

/// @title IModule
/// @notice Base interface that every module must implement.
interface IModule {
    /// @notice Called by the orchestrator when the module is installed.
    /// @param data Arbitrary init data passed by the account owner.
    function onInstall(bytes calldata data) external;

    /// @notice Called by the orchestrator when the module is uninstalled.
    /// @param data Arbitrary deinit data passed by the account owner.
    function onUninstall(bytes calldata data) external;

    /// @notice Reports whether the module supports a given module type.
    /// @param moduleTypeId One of the ModuleType constants.
    function isModuleType(uint256 moduleTypeId) external view returns (bool);
}
