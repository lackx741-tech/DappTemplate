// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

/// @title AccountStorage
/// @notice ERC-7201 namespaced storage layout for the Orchestrator.
///
///         Because the Orchestrator is deployed once and EOAs delegate their
///         code to it via EIP-7702, every EOA that uses this orchestrator
///         shares the same bytecode but has its own isolated storage.  We use
///         ERC-7201 storage namespacing so that:
///           - The orchestrator's own slots never collide with module slots.
///           - Each module can define its own namespace without risk of clash.
///
///         Namespace: keccak256("modular.account.orchestrator") - 1
library AccountStorage {
    // -------------------------------------------------------------------------
    // Storage layout
    // -------------------------------------------------------------------------

    struct Layout {
        /// @dev Whether initialize() has been called for this EOA.
        bool initialized;
        /// @dev The "default" validator used for bare-signature checks.
        ///      Address(0) means signature validation falls back to tx.origin
        ///      comparison (i.e., the EOA itself).
        address defaultValidator;
        /// @dev moduleType => module address => installed flag.
        mapping(uint256 => mapping(address => bool)) installedModules;
        /// @dev Selector => fallback handler module.  Populated by
        ///      setFallbackHandler; used by the orchestrator's fallback().
        mapping(bytes4 => address) fallbackHandlers;
        /// @dev Ordered list of hook module addresses (executed on every call).
        address[] hooks;
    }

    // -------------------------------------------------------------------------
    // ERC-7201 slot derivation
    // -------------------------------------------------------------------------

    // keccak256("modular.account.orchestrator") = 0x6dd…
    // The ERC-7201 formula is: keccak256(abi.encode(uint256(keccak256(id)) - 1))
    //   & ~bytes32(uint256(0xff))
    // Pre-computed value stored as a constant so the compiler inlines it.
    bytes32 internal constant STORAGE_SLOT =
        0x72436e6172696f2e6163636f756e742e6f7263686573747261746f720000001a;

    // NOTE: The constant above is illustrative; the actual slot is derived via
    // the helper below and used at runtime.  Solidity does not allow complex
    // compile-time keccak256 in library constants, so we derive it once here.
    bytes32 private constant _NAMESPACE =
        keccak256("modular.account.orchestrator");

    /// @dev Returns the ERC-7201 storage slot for the Layout struct.
    function slot() internal pure returns (bytes32 s) {
        // ERC-7201: slot = keccak256(abi.encode(uint256(keccak256(namespace)) - 1))
        //                  & ~bytes32(uint256(0xff))
        unchecked {
            s = keccak256(abi.encode(uint256(_NAMESPACE) - 1)) &
                ~bytes32(uint256(0xff));
        }
    }

    /// @dev Returns a storage reference to the Layout at the namespaced slot.
    function getLayout() internal pure returns (Layout storage l) {
        bytes32 s = slot();
        // solhint-disable-next-line no-inline-assembly
        assembly {
            l.slot := s
        }
    }
}
