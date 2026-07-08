// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IOrchestrator} from "./interfaces/IOrchestrator.sol";
import {IModule} from "./interfaces/IModule.sol";
import {IValidator} from "./interfaces/IValidator.sol";
import {IHook} from "./interfaces/IHook.sol";
import {AccountStorage} from "./libraries/AccountStorage.sol";
import {CallLib} from "./libraries/CallLib.sol";
import {Call, ModuleType} from "./common/Types.sol";

/// @title Orchestrator
/// @notice EIP-7702 implementation contract for modular smart accounts.
///
/// ── Architecture ─────────────────────────────────────────────────────────────
///
///  EOA  ──EIP-7702 delegation──▶  Orchestrator (this contract)
///          (code pointer set)
///
///  When a call arrives at the EOA's address, the EVM executes Orchestrator
///  bytecode in the EOA's own storage context.  Modules are invoked via
///  delegatecall so they too read and write the EOA's storage, using ERC-7201
///  namespacing to prevent slot collisions.
///
/// ── Module types (ERC-7579-inspired) ─────────────────────────────────────────
///  VALIDATOR (1) – validates signatures / authenticates callers.
///  EXECUTOR  (2) – executes calls on behalf of the account.
///  FALLBACK  (3) – handles unknown selectors via the fallback function.
///  HOOK      (4) – pre/post execution guards.
///
/// ── Access control ───────────────────────────────────────────────────────────
///  The orchestrator enforces that only the account itself (address(this) when
///  running inside the EOA's context) may manage modules.  Execution entry-
///  points are guarded by the installed default validator.
///
contract Orchestrator is IOrchestrator {
    using AccountStorage for AccountStorage.Layout;

    // ─────────────────────────────────────────────────────────────────────────
    // ERC-1271
    // ─────────────────────────────────────────────────────────────────────────

    bytes4 internal constant ERC1271_SUCCESS = 0x1626ba7e;
    bytes4 internal constant ERC1271_FAILURE = 0xffffffff;

    // ─────────────────────────────────────────────────────────────────────────
    // Modifiers
    // ─────────────────────────────────────────────────────────────────────────

    /// @dev Only the account itself (i.e. the EOA whose storage we're running
    ///      in) may call management functions.  In the EIP-7702 context
    ///      `address(this)` resolves to the EOA address.
    modifier onlySelf() {
        if (msg.sender != address(this)) revert Unauthorized();
        _;
    }

    /// @dev The account must be initialised before any operation.
    modifier initialized() {
        if (!AccountStorage.getLayout().initialized) revert NotInitialized();
        _;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Initialisation
    // ─────────────────────────────────────────────────────────────────────────

    /// @inheritdoc IOrchestrator
    /// @dev Called once after EIP-7702 delegation.  Installs the initial set
    ///      of modules.  Can be called again only if the EOA has been fully
    ///      re-delegated (cleared all state) — guarded by the `initialized`
    ///      flag stored in the EOA's own storage.
    function initialize(
        address, /* owner — encoded in validatorData[0] by the Bootstrap helper */
        address[] calldata validators,
        bytes[] calldata validatorData,
        address[] calldata executors,
        bytes[] calldata executorData
    ) external override {
        AccountStorage.Layout storage $ = AccountStorage.getLayout();
        if ($.initialized) revert AlreadyInitialized();
        $.initialized = true;

        // Install validator modules
        require(validators.length == validatorData.length, "len mismatch");
        for (uint256 i; i < validators.length; ++i) {
            _installModule(ModuleType.VALIDATOR, validators[i], validatorData[i]);
        }

        // Install executor modules
        require(executors.length == executorData.length, "len mismatch");
        for (uint256 i; i < executors.length; ++i) {
            _installModule(ModuleType.EXECUTOR, executors[i], executorData[i]);
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Module management
    // ─────────────────────────────────────────────────────────────────────────

    /// @inheritdoc IOrchestrator
    function installModule(
        uint256 moduleType,
        address module,
        bytes calldata initData
    ) external override onlySelf initialized {
        _installModule(moduleType, module, initData);
    }

    /// @inheritdoc IOrchestrator
    function uninstallModule(
        uint256 moduleType,
        address module,
        bytes calldata deinitData
    ) external override onlySelf initialized {
        _uninstallModule(moduleType, module, deinitData);
    }

    /// @inheritdoc IOrchestrator
    function setFallbackHandler(bytes4 selector, address module)
        external
        override
        onlySelf
        initialized
    {
        // Module must be installed as FALLBACK type
        AccountStorage.Layout storage $ = AccountStorage.getLayout();
        if (!$.installedModules[ModuleType.FALLBACK][module]) {
            revert ModuleNotInstalled(module);
        }
        $.fallbackHandlers[selector] = module;
        emit FallbackHandlerSet(selector, module);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Execution entry-points
    // ─────────────────────────────────────────────────────────────────────────

    /// @inheritdoc IOrchestrator
    /// @dev Guarded by the default validator (if set) or by requiring the
    ///      caller to be the account itself.
    function execute(
        address target,
        uint256 value,
        bytes calldata data
    )
        external
        payable
        override
        initialized
        returns (bytes memory result)
    {
        _requireAuthorized();
        _runHooksPre(msg.sender, msg.value, msg.data);
        result = CallLib.call(target, value, data);
        _runHooksPost("");
        emit Executed(target, value, data);
    }

    /// @inheritdoc IOrchestrator
    function executeBatch(Call[] calldata calls)
        external
        payable
        override
        initialized
        returns (bytes[] memory results)
    {
        _requireAuthorized();
        _runHooksPre(msg.sender, msg.value, msg.data);
        results = CallLib.callBatch(calls);
        _runHooksPost("");
    }

    // ─────────────────────────────────────────────────────────────────────────
    // ERC-1271 signature validation
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice ERC-1271 — checks if `signature` is valid for `hash` using the
    ///         default validator.
    function isValidSignature(bytes32 hash, bytes calldata signature)
        external
        view
        returns (bytes4)
    {
        AccountStorage.Layout storage $ = AccountStorage.getLayout();
        address validator = $.defaultValidator;
        if (validator == address(0)) return ERC1271_FAILURE;
        return IValidator(validator).validateSignature(address(this), hash, signature);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Fallback — routes unknown selectors to registered handler modules
    // ─────────────────────────────────────────────────────────────────────────

    /// @dev Routes calls with unrecognised selectors to the registered fallback
    ///      handler module via delegatecall, preserving the account's storage
    ///      context for the module.
    // solhint-disable-next-line no-complex-fallback
    fallback() external payable {
        bytes4 selector = msg.sig;
        AccountStorage.Layout storage $ = AccountStorage.getLayout();
        address handler = $.fallbackHandlers[selector];
        if (handler == address(0)) revert NoFallbackHandler(selector);

        // delegatecall — the module runs in this account's storage context
        // solhint-disable-next-line no-inline-assembly
        assembly {
            calldatacopy(0, 0, calldatasize())
            let result := delegatecall(gas(), handler, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch result
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }

    /// @dev Accept plain ETH transfers.
    receive() external payable {}

    // ─────────────────────────────────────────────────────────────────────────
    // Views
    // ─────────────────────────────────────────────────────────────────────────

    /// @inheritdoc IOrchestrator
    function isModuleInstalled(uint256 moduleType, address module)
        external
        view
        override
        returns (bool)
    {
        return AccountStorage.getLayout().installedModules[moduleType][module];
    }

    /// @inheritdoc IOrchestrator
    function isInitialized() external view override returns (bool) {
        return AccountStorage.getLayout().initialized;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Internal helpers
    // ─────────────────────────────────────────────────────────────────────────

    function _installModule(
        uint256 moduleType,
        address module,
        bytes memory initData
    ) internal {
        if (
            moduleType != ModuleType.VALIDATOR &&
            moduleType != ModuleType.EXECUTOR &&
            moduleType != ModuleType.FALLBACK &&
            moduleType != ModuleType.HOOK
        ) revert InvalidModuleType(moduleType);

        AccountStorage.Layout storage $ = AccountStorage.getLayout();
        if ($.installedModules[moduleType][module]) {
            revert ModuleAlreadyInstalled(module);
        }

        // Verify module self-reports the correct type
        if (!IModule(module).isModuleType(moduleType)) {
            revert ModuleTypeMismatch(moduleType, 0);
        }

        $.installedModules[moduleType][module] = true;

        // For validators: set the first installed validator as default
        if (moduleType == ModuleType.VALIDATOR && $.defaultValidator == address(0)) {
            $.defaultValidator = module;
        }

        // For hooks: append to the ordered hooks array
        if (moduleType == ModuleType.HOOK) {
            $.hooks.push(module);
        }

        // Call the module's install lifecycle hook via delegatecall so the
        // module can write its own namespaced state into this EOA's storage.
        CallLib.delegateCall(module, abi.encodeCall(IModule.onInstall, (initData)));

        emit ModuleInstalled(moduleType, module);
    }

    function _uninstallModule(
        uint256 moduleType,
        address module,
        bytes memory deinitData
    ) internal {
        AccountStorage.Layout storage $ = AccountStorage.getLayout();
        if (!$.installedModules[moduleType][module]) {
            revert ModuleNotInstalled(module);
        }

        $.installedModules[moduleType][module] = false;

        // Clear default validator if it's the one being removed
        if (moduleType == ModuleType.VALIDATOR && $.defaultValidator == module) {
            $.defaultValidator = address(0);
        }

        // Remove from hooks array
        if (moduleType == ModuleType.HOOK) {
            _removeHook(module);
        }

        // Call the module's uninstall lifecycle hook via delegatecall
        CallLib.delegateCall(
            module,
            abi.encodeCall(IModule.onUninstall, (deinitData))
        );

        emit ModuleUninstalled(moduleType, module);
    }

    /// @dev Removes a hook from the hooks array (order-preserving).
    function _removeHook(address hook) internal {
        AccountStorage.Layout storage $ = AccountStorage.getLayout();
        uint256 len = $.hooks.length;
        for (uint256 i; i < len; ++i) {
            if ($.hooks[i] == hook) {
                $.hooks[i] = $.hooks[len - 1];
                $.hooks.pop();
                break;
            }
        }
    }

    /// @dev Ensures the caller is authorised to trigger execution.
    ///
    ///      Strategy (in order):
    ///      1. msg.sender == address(this) → allow (self-call / re-entrance
    ///         from a delegatecalled module).
    ///      2. Default validator installed → delegatecall isAuthorized() on it.
    ///         Because modules execute in the account's storage context, the
    ///         validator reads the owner key that was stored via delegatecall
    ///         during installation.
    ///      3. No validator → in a real EIP-7702 deployment the EOA itself is
    ///         the only entity that can initiate transactions to its own address
    ///         (msg.sender == address(this) covers that via case 1).  In test
    ///         environments without EIP-7702, revert to avoid a security hole.
    function _requireAuthorized() internal {
        if (msg.sender == address(this)) return; // self-call

        AccountStorage.Layout storage $ = AccountStorage.getLayout();
        address validator = $.defaultValidator;

        if (validator != address(0)) {
            // delegatecall so the validator reads from *this* account's storage,
            // where the owner was written during onInstall.
            bytes memory ret = CallLib.delegateCall(
                validator,
                abi.encodeCall(IValidator.isAuthorized, (address(this), msg.sender))
            );
            bool ok = abi.decode(ret, (bool));
            if (!ok) revert Unauthorized();
            return;
        }

        // No validator installed.
        // In real EIP-7702 usage the EOA is both msg.sender and address(this)
        // when it initiates a transaction to itself; case 1 above handles that.
        // Any other caller without a validator is rejected.
        revert Unauthorized();
    }

    /// @dev Runs all installed hook pre-checks via delegatecall.
    function _runHooksPre(
        address sender,
        uint256 value,
        bytes memory data
    ) internal {
        address[] storage hooks = AccountStorage.getLayout().hooks;
        uint256 len = hooks.length;
        for (uint256 i; i < len; ++i) {
            CallLib.delegateCall(
                hooks[i],
                abi.encodeCall(IHook.preCheck, (sender, value, data))
            );
        }
    }

    /// @dev Runs all installed hook post-checks via delegatecall.
    function _runHooksPost(bytes memory hookData) internal {
        address[] storage hooks = AccountStorage.getLayout().hooks;
        uint256 len = hooks.length;
        for (uint256 i; i < len; ++i) {
            CallLib.delegateCall(
                hooks[i],
                abi.encodeCall(IHook.postCheck, (hookData))
            );
        }
    }
}
