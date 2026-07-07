// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

/// @title ECDSA
/// @notice Minimal ECDSA signature recovery helpers.
///         Derived from OpenZeppelin Contracts v5 (MIT licence).
library ECDSA {
    // ─────────────────────────────────────────────────────────────────────────
    // Errors
    // ─────────────────────────────────────────────────────────────────────────

    error InvalidSignature();

    // ─────────────────────────────────────────────────────────────────────────
    // Recovery
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Recover the signer of `hash` from a 65-byte `sig` (r, s, v).
    ///         Returns address(0) for a malformed or malleable signature rather
    ///         than reverting — callers should treat address(0) as failure.
    function recover(bytes32 hash, bytes memory sig)
        internal
        pure
        returns (address signer)
    {
        if (sig.length != 65) return address(0);

        bytes32 r;
        bytes32 s;
        uint8 v;
        // solhint-disable-next-line no-inline-assembly
        assembly {
            r := mload(add(sig, 0x20))
            s := mload(add(sig, 0x40))
            v := byte(0, mload(add(sig, 0x60)))
        }

        // Guard against signature malleability (upper-half s values)
        if (uint256(s) > 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0) {
            return address(0);
        }

        signer = ecrecover(hash, v, r, s);
    }

    /// @notice As `recover` but for a calldataslice `sig`.
    ///         Copies the calldata slice into memory then delegates.
    function recoverCalldata(bytes32 hash, bytes calldata sig)
        internal
        pure
        returns (address signer)
    {
        return recover(hash, sig);
    }

    /// @notice Wraps `hash` in the Ethereum signed message envelope and then
    ///         recovers the signer.
    function recoverEthSigned(bytes32 hash, bytes memory sig)
        internal
        pure
        returns (address)
    {
        return recover(toEthSignedMessageHash(hash), sig);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Hash helpers
    // ─────────────────────────────────────────────────────────────────────────

    /// @notice Returns the keccak256 of the Ethereum signed-message prefixed
    ///         hash: keccak256("\x19Ethereum Signed Message:\n32" || hash).
    function toEthSignedMessageHash(bytes32 hash)
        internal
        pure
        returns (bytes32)
    {
        return
            keccak256(
                abi.encodePacked("\x19Ethereum Signed Message:\n32", hash)
            );
    }
}
