// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {ECDSA} from "../../libraries/ECDSA.sol";
import {BaseModule} from "../BaseModule.sol";
import {IModule} from "../../interfaces/IModule.sol";
import {IValidator} from "../../interfaces/IValidator.sol";
import {ModuleType} from "../../common/Types.sol";

/// @title ECDSAValidator
/// @notice Validator module that authenticates callers and signatures using a
///         single ECDSA owner key per account.
///
/// ── Storage ───────────────────────────────────────────────────────────────────
///  Each account has its own namespaced storage slot (ERC-7201).  The stored
///  value is the `owner` address.  Because this module is always called via
///  delegatecall from the Orchestrator, `address(this)` refers to the EOA
///  (account) address.
///
contract ECDSAValidator is BaseModule, IValidator {
    using ECDSA for bytes32;

    // ─────────────────────────────────────────────────────────────────────────
    // ERC-7201 namespaced storage
    // ─────────────────────────────────────────────────────────────────────────

    // keccak256("modular.account.ecdsa.validator") - 1, masked
    bytes32 private constant _NAMESPACE =
        keccak256("modular.account.ecdsa.validator");

    struct ECDSAStorage {
        address owner;
    }

    function _ecdsaStorage() private pure returns (ECDSAStorage storage s) {
        bytes32 slot;
        unchecked {
            slot =
                keccak256(abi.encode(uint256(_NAMESPACE) - 1)) &
                ~bytes32(uint256(0xff));
        }
        // solhint-disable-next-line no-inline-assembly
        assembly {
            s.slot := slot
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // ERC-1271 magic value
    // ─────────────────────────────────────────────────────────────────────────

    bytes4 internal constant _ERC1271_SUCCESS = 0x1626ba7e;
    bytes4 internal constant _ERC1271_FAILURE = 0xffffffff;

    // ─────────────────────────────────────────────────────────────────────────
    // Events
    // ─────────────────────────────────────────────────────────────────────────

    event OwnerSet(address indexed account, address indexed owner);

    // ─────────────────────────────────────────────────────────────────────────
    // Errors
    // ─────────────────────────────────────────────────────────────────────────

    error ZeroOwner();
    error InvalidSignatureLength();

    // ─────────────────────────────────────────────────────────────────────────
    // IModule
    // ─────────────────────────────────────────────────────────────────────────

    function isModuleType(uint256 moduleTypeId)
        public
        pure
        override(BaseModule, IModule)
        returns (bool)
    {
        return moduleTypeId == ModuleType.VALIDATOR;
    }

    /// @dev initData must be abi.encode(address owner).
    function _onInstall(bytes calldata initData) internal override {
        address owner = abi.decode(initData, (address));
        if (owner == address(0)) revert ZeroOwner();
        _ecdsaStorage().owner = owner;
        emit OwnerSet(address(this), owner);
    }

    function _onUninstall(bytes calldata) internal override {
        delete _ecdsaStorage().owner;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // IValidator
    // ─────────────────────────────────────────────────────────────────────────

    /// @inheritdoc IValidator
    /// @dev Expects `signature` to be a personal-sign (EIP-191) signature over
    ///      `hash`.  The Ethereum signed-message prefix is applied internally:
    ///      recovered = ecrecover(keccak256("\x19Ethereum Signed Message:\n32" || hash), sig)
    function validateSignature(
        address account,
        bytes32 hash,
        bytes calldata signature
    ) external view override returns (bytes4) {
        address storedOwner = _ownerOf(account);
        if (storedOwner == address(0)) return _ERC1271_FAILURE;

        // Apply the EIP-191 prefix so dApps can sign with `eth_sign` /
        // `personal_sign` and the recovered address matches the stored owner.
        address recovered = ECDSA.recover(
            ECDSA.toEthSignedMessageHash(hash),
            signature
        );
        return recovered == storedOwner ? _ERC1271_SUCCESS : _ERC1271_FAILURE;
    }

    /// @inheritdoc IValidator
    function isAuthorized(address account, address signer)
        external
        view
        override
        returns (bool)
    {
        return signer == _ownerOf(account);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Owner management (called by the account, i.e., via self-call)
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Replace the owner.  Must be called by the account itself
    ///         (self-call through the Orchestrator).
    function setOwner(address newOwner) external onlyFromAccount {
        if (newOwner == address(0)) revert ZeroOwner();
        _ecdsaStorage().owner = newOwner;
        emit OwnerSet(address(this), newOwner);
    }

    /// @notice Returns the current owner of the calling account.
    function getOwner(address account) external view returns (address) {
        return _ownerOf(account);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Internal
    // ─────────────────────────────────────────────────────────────────────────

    /// @dev When called via delegatecall, `address(this)` is the account, so
    ///      the namespaced storage already points to the correct slot.
    ///      The `account` parameter is kept for interface clarity but the actual
    ///      storage read uses the namespaced slot directly.
    function _ownerOf(address /*account*/) internal view returns (address) {
        return _ecdsaStorage().owner;
    }
}
