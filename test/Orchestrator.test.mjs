import { describe, it, before, beforeEach } from "node:test";
import assert from "node:assert/strict";
import hre from "hardhat";

// ── Network / ethers setup ───────────────────────────────────────────────
let conn;
before(async () => {
  conn = await hre.network.getOrCreate("default");
});

function eth() { return conn.ethers; }

function encodeOwner(addr) {
  return eth().AbiCoder.defaultAbiCoder().encode(["address"], [addr]);
}

// ── Shared fixtures ──────────────────────────────────────────────────────
describe("Orchestrator – EIP-7702 modular account", async () => {
  let owner, alice, attacker;
  let Orchestrator, ECDSAValidator, BatchExecutor, Bootstrap, MockCounter, TestValidatorProxy;
  let ecdsaValidator, batchExecutor, bootstrap;

  before(async () => {
    [owner, alice, attacker] = await eth().getSigners();
    [Orchestrator, ECDSAValidator, BatchExecutor, Bootstrap, MockCounter, TestValidatorProxy] =
      await Promise.all([
        eth().getContractFactory("Orchestrator"),
        eth().getContractFactory("ECDSAValidator"),
        eth().getContractFactory("BatchExecutor"),
        eth().getContractFactory("Bootstrap"),
        eth().getContractFactory("MockCounter"),
        eth().getContractFactory("TestValidatorProxy"),
      ]);
    [ecdsaValidator, batchExecutor, bootstrap] = await Promise.all([
      ECDSAValidator.deploy(),
      BatchExecutor.deploy(),
      Bootstrap.deploy(),
    ]);
  });

  let orchestrator;
  beforeEach(async () => {
    orchestrator = await Orchestrator.deploy();
  });

  // ─────────────────────────────────────────────────────────────────────
  // Initialisation
  // ─────────────────────────────────────────────────────────────────────

  describe("initialize()", async () => {
    it("sets isInitialized() to true", async () => {
      const validatorAddr = await ecdsaValidator.getAddress();
      await orchestrator.initialize(
        owner.address,
        [validatorAddr], [encodeOwner(owner.address)],
        [await batchExecutor.getAddress()], ["0x"]
      );
      assert.equal(await orchestrator.isInitialized(), true);
    });

    it("reverts on a second initialization attempt", async () => {
      const validatorAddr = await ecdsaValidator.getAddress();
      const initData = encodeOwner(owner.address);
      await orchestrator.initialize(owner.address, [validatorAddr], [initData], [], []);
      await assert.rejects(
        orchestrator.initialize(owner.address, [validatorAddr], [initData], [], []),
        /AlreadyInitialized/
      );
    });

    it("reverts execute() before initialization", async () => {
      await assert.rejects(
        orchestrator.execute(alice.address, 0, "0x"),
        /NotInitialized/
      );
    });

    it("marks the validator as installed (type 1)", async () => {
      const validatorAddr = await ecdsaValidator.getAddress();
      await orchestrator.initialize(
        owner.address, [validatorAddr], [encodeOwner(owner.address)], [], []
      );
      assert.equal(await orchestrator.isModuleInstalled(1, validatorAddr), true);
    });

    it("marks the executor as installed (type 2)", async () => {
      const executorAddr = await batchExecutor.getAddress();
      await orchestrator.initialize(owner.address, [], [], [executorAddr], ["0x"]);
      assert.equal(await orchestrator.isModuleInstalled(2, executorAddr), true);
    });

    it("reverts execute() when no validator is installed (external caller)", async () => {
      // No validator: external callers must use a validator; without one only
      // self-calls (msg.sender == address(this)) are allowed.
      await orchestrator.initialize(owner.address, [], [], [], []);
      await assert.rejects(
        orchestrator.connect(owner).execute(alice.address, 0, "0x"),
        /Unauthorized/
      );
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // Bootstrap helper
  // ─────────────────────────────────────────────────────────────────────

  describe("Bootstrap", async () => {
    it("initialises an account via bootstrap()", async () => {
      const orchestratorAddr = await orchestrator.getAddress();
      const validatorAddr = await ecdsaValidator.getAddress();
      await bootstrap.bootstrap(
        orchestratorAddr, owner.address,
        [validatorAddr], [encodeOwner(owner.address)],
        [], []
      );
      assert.equal(await orchestrator.isInitialized(), true);
    });

    it("encodeOwnerInitData returns ABI-encoded owner", async () => {
      const encoded = await bootstrap.encodeOwnerInitData(owner.address);
      const [decoded] = eth().AbiCoder.defaultAbiCoder().decode(["address"], encoded);
      assert.equal(decoded, owner.address);
    });

    it("reverts if account address is zero", async () => {
      await assert.rejects(
        bootstrap.bootstrap(eth().ZeroAddress, owner.address, [], [], [], []),
        /ZeroAddress/
      );
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // Module management
  // ─────────────────────────────────────────────────────────────────────

  describe("isModuleInstalled()", async () => {
    it("returns false for an unregistered module", async () => {
      await orchestrator.initialize(owner.address, [], [], [], []);
      assert.equal(await orchestrator.isModuleInstalled(1, await ecdsaValidator.getAddress()), false);
    });

    it("cross-type lookup returns false", async () => {
      const validatorAddr = await ecdsaValidator.getAddress();
      await orchestrator.initialize(owner.address, [validatorAddr], [encodeOwner(owner.address)], [], []);
      // Installed as VALIDATOR (1); querying EXECUTOR (2) should return false
      assert.equal(await orchestrator.isModuleInstalled(2, validatorAddr), false);
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // Execution (with ECDSAValidator installed)
  // ─────────────────────────────────────────────────────────────────────

  describe("execute() — with ECDSAValidator", async () => {
    let counter;

    beforeEach(async () => {
      counter = await MockCounter.deploy();
      // Install ECDSAValidator so owner can call execute()
      const validatorAddr = await ecdsaValidator.getAddress();
      await orchestrator.initialize(
        owner.address,
        [validatorAddr], [encodeOwner(owner.address)],
        [], []
      );
    });

    it("calls a target contract", async () => {
      const data = counter.interface.encodeFunctionData("increment", []);
      await orchestrator.connect(owner).execute(await counter.getAddress(), 0, data);
      assert.equal(await counter.count(), 1n);
    });

    it("forwards ETH to target", async () => {
      const amount = eth().parseEther("0.5");
      await owner.sendTransaction({ to: await orchestrator.getAddress(), value: amount });
      const before = await eth().provider.getBalance(alice.address);
      await orchestrator.connect(owner).execute(alice.address, amount, "0x");
      const after = await eth().provider.getBalance(alice.address);
      assert.equal(after - before, amount);
    });

    it("reverts for an unauthorised caller", async () => {
      const data = counter.interface.encodeFunctionData("increment", []);
      await assert.rejects(
        orchestrator.connect(attacker).execute(await counter.getAddress(), 0, data),
        /Unauthorized/
      );
    });

    it("emits Executed event", async () => {
      const data = counter.interface.encodeFunctionData("increment", []);
      const counterAddr = await counter.getAddress();
      const tx = await orchestrator.connect(owner).execute(counterAddr, 0, data);
      const receipt = await tx.wait();
      const event = receipt.logs.find(
        l => l.topics[0] === orchestrator.interface.getEvent("Executed").topicHash
      );
      assert.ok(event, "Executed event should be emitted");
    });
  });

  describe("executeBatch() — with ECDSAValidator", async () => {
    let counter;

    beforeEach(async () => {
      counter = await MockCounter.deploy();
      const validatorAddr = await ecdsaValidator.getAddress();
      await orchestrator.initialize(
        owner.address,
        [validatorAddr], [encodeOwner(owner.address)],
        [], []
      );
    });

    it("executes multiple calls atomically", async () => {
      const counterAddr = await counter.getAddress();
      const data = counter.interface.encodeFunctionData("increment", []);
      const calls = Array.from({ length: 5 }, () => ({ target: counterAddr, value: 0, data }));
      await orchestrator.connect(owner).executeBatch(calls);
      assert.equal(await counter.count(), 5n);
    });

    it("reverts entire batch on sub-call failure", async () => {
      const counterAddr = await counter.getAddress();
      const goodData = counter.interface.encodeFunctionData("increment", []);
      const badData = "0xdeadbeef"; // no such function
      const calls = [
        { target: counterAddr, value: 0, data: goodData },
        { target: counterAddr, value: 0, data: badData }, // will fail
      ];
      await assert.rejects(orchestrator.connect(owner).executeBatch(calls));
      // Counter should still be 0 (whole batch reverted)
      assert.equal(await counter.count(), 0n);
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // Fallback routing
  // ─────────────────────────────────────────────────────────────────────

  describe("fallback()", async () => {
    it("reverts with NoFallbackHandler for an unknown selector", async () => {
      await orchestrator.initialize(owner.address, [], [], [], []);
      await assert.rejects(
        owner.sendTransaction({
          to: await orchestrator.getAddress(),
          data: "0xdeadbeef",
        })
      );
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // ECDSAValidator module
  // ─────────────────────────────────────────────────────────────────────

  describe("ECDSAValidator", async () => {
    it("isModuleType: VALIDATOR=true, EXECUTOR=false, HOOK=false", async () => {
      assert.equal(await ecdsaValidator.isModuleType(1), true);
      assert.equal(await ecdsaValidator.isModuleType(2), false);
      assert.equal(await ecdsaValidator.isModuleType(4), false);
    });

    it("validates a correct ECDSA signature via delegatecall context", async () => {
      const proxy = await TestValidatorProxy.deploy(await ecdsaValidator.getAddress());
      await proxy.install(encodeOwner(owner.address));

      const hash = eth().keccak256(eth().toUtf8Bytes("hello world"));
      // ethers signMessage prepends "\x19Ethereum Signed Message:\n32"
      const sig = await owner.signMessage(eth().getBytes(hash));

      const result = await proxy.validateSignature.staticCall(owner.address, hash, sig);
      assert.equal(result, "0x1626ba7e"); // ERC1271_SUCCESS
    });

    it("rejects a signature from the wrong key", async () => {
      const proxy = await TestValidatorProxy.deploy(await ecdsaValidator.getAddress());
      await proxy.install(encodeOwner(owner.address));

      const hash = eth().keccak256(eth().toUtf8Bytes("hello world"));
      const sig = await attacker.signMessage(eth().getBytes(hash));

      const result = await proxy.validateSignature.staticCall(owner.address, hash, sig);
      assert.equal(result, "0xffffffff"); // ERC1271_FAILURE
    });

    it("isAuthorized: returns true for owner, false for attacker", async () => {
      const proxy = await TestValidatorProxy.deploy(await ecdsaValidator.getAddress());
      await proxy.install(encodeOwner(owner.address));

      assert.equal(await proxy.isAuthorized.staticCall(owner.address, owner.address), true);
      assert.equal(await proxy.isAuthorized.staticCall(owner.address, attacker.address), false);
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // ERC-7201 storage isolation
  // ─────────────────────────────────────────────────────────────────────

  describe("Storage isolation (ERC-7201)", async () => {
    it("two orchestrators have independent storage", async () => {
      const orchestrator2 = await Orchestrator.deploy();
      const validatorAddr = await ecdsaValidator.getAddress();

      await orchestrator.initialize(
        owner.address, [validatorAddr], [encodeOwner(owner.address)], [], []
      );

      assert.equal(await orchestrator.isInitialized(), true);
      assert.equal(await orchestrator2.isInitialized(), false);
    });

    it("validator owner in orchestrator1 is unrelated to orchestrator2", async () => {
      const validatorAddr = await ecdsaValidator.getAddress();

      const orchestrator2 = await Orchestrator.deploy();
      await orchestrator.initialize(
        owner.address, [validatorAddr], [encodeOwner(owner.address)], [], []
      );
      await orchestrator2.initialize(
        alice.address, [validatorAddr], [encodeOwner(alice.address)], [], []
      );

      // owner can call orchestrator1 but not orchestrator2
      const counter = await MockCounter.deploy();
      const data = counter.interface.encodeFunctionData("increment", []);
      const counterAddr = await counter.getAddress();

      await orchestrator.connect(owner).execute(counterAddr, 0, data);
      assert.equal(await counter.count(), 1n);

      await assert.rejects(
        orchestrator2.connect(owner).execute(counterAddr, 0, data),
        /Unauthorized/
      );
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // ETH reception
  // ─────────────────────────────────────────────────────────────────────

  describe("receive()", async () => {
    it("accepts ETH transfers", async () => {
      await orchestrator.initialize(owner.address, [], [], [], []);
      const amount = eth().parseEther("1");
      await owner.sendTransaction({ to: await orchestrator.getAddress(), value: amount });
      const bal = await eth().provider.getBalance(await orchestrator.getAddress());
      assert.equal(bal, amount);
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // BatchExecutor module
  // ─────────────────────────────────────────────────────────────────────

  describe("BatchExecutor", async () => {
    it("isModuleType: EXECUTOR=true, VALIDATOR=false", async () => {
      assert.equal(await batchExecutor.isModuleType(2), true);
      assert.equal(await batchExecutor.isModuleType(1), false);
    });
  });
});
