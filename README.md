# DappTemplate — EIP-7702 Modular Account System

A **Safe/Diamond/Kernel-style modular smart account** designed for [EIP-7702](https://eips.ethereum.org/EIPS/eip-7702) delegated EOAs.

Modules execute inside the **orchestrator's storage context** via `delegatecall`, giving them full access to the account's namespaced state while keeping the EOA's address stable.

---

## Architecture

```
EOA (e.g. 0xABC…)
  │
  └──[EIP-7702 code delegation]──▶ Orchestrator (single deployed instance)
                                         │
                          ┌──────────────┼──────────────┐
                          ▼              ▼              ▼
                    ECDSAValidator   BatchExecutor    (Hooks)
                   (delegatecall)   (delegatecall)  (delegatecall)
```

- The **Orchestrator** is deployed once; any EOA can set its code pointer to it via EIP-7702.
- Every module is invoked via `delegatecall`, so it reads/writes the EOA's own storage.
- **ERC-7201 namespaced storage** prevents slot collisions between the orchestrator and modules.

### Module types (ERC-7579-inspired)

| ID | Name      | Purpose                                                    |
|----|-----------|------------------------------------------------------------|
| 1  | VALIDATOR | Authenticates callers; validates ERC-1271 signatures       |
| 2  | EXECUTOR  | Executes calls from the account (batching, limits, …)      |
| 3  | FALLBACK  | Handles unknown function selectors via the fallback        |
| 4  | HOOK      | Pre/post execution guards                                  |

---

## Contracts

| File | Description |
|------|-------------|
| `contracts/Orchestrator.sol` | Main EIP-7702 implementation — module router, storage manager, execution entry-points |
| `contracts/Bootstrap.sol` | One-shot init helper — calls `initialize()` on a freshly delegated EOA |
| `contracts/interfaces/IOrchestrator.sol` | Full orchestrator interface |
| `contracts/interfaces/IModule.sol` | Base interface every module must implement |
| `contracts/interfaces/IValidator.sol` | Validator module interface |
| `contracts/interfaces/IExecutor.sol` | Executor module interface |
| `contracts/interfaces/IHook.sol` | Hook module interface |
| `contracts/modules/BaseModule.sol` | Abstract base with lifecycle guards |
| `contracts/modules/validators/ECDSAValidator.sol` | Single-owner ECDSA validator (ERC-1271 compatible) |
| `contracts/modules/executors/BatchExecutor.sol` | Atomic multi-call executor |
| `contracts/libraries/AccountStorage.sol` | ERC-7201 namespaced storage layout |
| `contracts/libraries/CallLib.sol` | Low-level call / delegatecall helpers |
| `contracts/libraries/ECDSA.sol` | Minimal ECDSA recovery library |

---

## EIP-7702 Bootstrap Flow

1. **Sign** an EIP-7702 authorisation tuple pointing to the deployed `Orchestrator` address.
2. **Submit** a type-4 transaction containing the authorisation and a call to `Bootstrap.bootstrap(…)`.
3. The `Orchestrator` runs `initialize(…)` in the EOA's storage context, installing the chosen modules.

```js
// Example (pseudo-code using a type-4 tx sender)
const auth = signEip7702Auth({ address: ORCHESTRATOR_ADDR, nonce, chainId });
const initData = ethers.AbiCoder.defaultAbiCoder().encode(["address"], [ownerAddr]);

await sendType4Tx({
  authorizationList: [auth],
  to: BOOTSTRAP_ADDR,
  data: bootstrap.interface.encodeFunctionData("bootstrap", [
    eoaAddress,
    ownerAddr,
    [ECDSA_VALIDATOR_ADDR],  // validators
    [initData],              // validator init-data
    [BATCH_EXECUTOR_ADDR],   // executors
    ["0x"],                  // executor init-data
  ]),
});
```

---

## Development

### Prerequisites
- Node.js ≥ 20

### Install
```bash
npm install
```

### Compile
```bash
npm run compile
```

### Test
```bash
npm test
```

### Deploy (local)
```bash
npm run deploy:local
```

---

## Storage namespacing (ERC-7201)

Both the orchestrator and modules use the ERC-7201 formula to derive isolated storage slots:

```
slot = keccak256(abi.encode(uint256(keccak256("namespace")) - 1)) & ~bytes32(uint256(0xff))
```

| Namespace | Contract |
|-----------|----------|
| `modular.account.orchestrator` | Orchestrator |
| `modular.account.ecdsa.validator` | ECDSAValidator |

---

## Extending the system

### Add a new module

1. Inherit from `BaseModule`.
2. Override `isModuleType()` to return `true` for your module's type.
3. Override `_onInstall` / `_onUninstall` to manage per-account state.
4. Implement the relevant interface (`IValidator`, `IExecutor`, `IHook`).
5. Install via `orchestrator.installModule(type, address, initData)`.

```solidity
// Minimal executor example
contract MyExecutor is BaseModule, IExecutor {
    function isModuleType(uint256 t) public pure override returns (bool) {
        return t == ModuleType.EXECUTOR;
    }

    function executeBatch(Call[] calldata calls)
        external payable override onlyFromAccount
        returns (bytes[] memory results)
    {
        // custom logic…
    }
}
```

---

## License

MIT
