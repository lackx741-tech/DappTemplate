// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IModule} from "./IModule.sol";

/// @title IValidator
/// @notice Interface for validator modules that authenticate callers or sign
///         off on operations.
interface IValidator is IModule {
    /// @notice Validates an EIP-712-style signature on behalf of an account.
    /// @param account  The account whose validator this is.
    /// @param hash     The hash of the data being validated.
    /// @param signature Raw signature bytes.
    /// @return magicValue ERC-1271 magic value (0x1626ba7e) on success, or
    ///                    0xffffffff on failure.
    function validateSignature(
        address account,
        bytes32 hash,
        bytes calldata signature
    ) external view returns (bytes4 magicValue);

    /// @notice Returns whether the given signer is authorised for `account`.
    function isAuthorized(address account, address signer)
        external
        view
        returns (bool);
}
