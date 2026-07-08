// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {IValidator} from "../interfaces/IValidator.sol";
import {IModule} from "../interfaces/IModule.sol";

/// @dev Minimal proxy used in tests to simulate the delegatecall context for
///      validator modules.  Stores nothing of its own; the validator module
///      writes into this contract's storage via delegatecall.
contract TestValidatorProxy {
    address private immutable _validator;

    constructor(address validator) {
        _validator = validator;
    }

    /// @notice Delegates onInstall to the validator.
    function install(bytes calldata initData) external {
        (bool ok, bytes memory ret) = _validator.delegatecall(
            abi.encodeCall(IModule.onInstall, (initData))
        );
        require(ok, string(ret));
    }

    /// @notice Delegates validateSignature to the validator via delegatecall
    ///         so the validator reads storage from this proxy (same context as
    ///         the one set up during install).
    function validateSignature(
        address account,
        bytes32 hash,
        bytes calldata sig
    ) external returns (bytes4) {
        (bool ok, bytes memory ret) = _validator.delegatecall(
            abi.encodeCall(IValidator.validateSignature, (account, hash, sig))
        );
        require(ok, string(ret));
        return abi.decode(ret, (bytes4));
    }

    /// @notice Delegates isAuthorized to the validator via delegatecall.
    function isAuthorized(address account, address signer)
        external
        returns (bool)
    {
        (bool ok, bytes memory ret) = _validator.delegatecall(
            abi.encodeCall(IValidator.isAuthorized, (account, signer))
        );
        require(ok, string(ret));
        return abi.decode(ret, (bool));
    }
}
