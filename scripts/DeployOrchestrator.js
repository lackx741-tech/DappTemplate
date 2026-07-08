/**
 * DeployOrchestrator.js
 *
 * Deploys the full EIP-7702 modular account system:
 *   1. Orchestrator   — the EIP-7702 implementation contract
 *   2. ECDSAValidator — ownership validator module
 *   3. BatchExecutor  — batch-execution executor module
 *   4. Bootstrap      — one-shot initialisation helper
 *
 * Usage (local Hardhat node):
 *   npx hardhat run scripts/DeployOrchestrator.js
 *
 * Usage (fork / testnet):
 *   npx hardhat run scripts/DeployOrchestrator.js --network <name>
 *
 * EIP-7702 bootstrap flow (off-chain steps):
 *   1. Sign an EIP-7702 authorisation tuple pointing to the deployed
 *      Orchestrator address.
 *   2. Submit a type-4 transaction that includes the authorisation and
 *      calls Bootstrap.bootstrap(yourEOA, owner, validators, ...).
 */

import hre from "hardhat";

async function main() {
  const conn = await hre.network.getOrCreate("default");
  const eth = conn.ethers;
  const [deployer] = await eth.getSigners();

  console.log(`\nDeploying EIP-7702 modular account system`);
  console.log(`  Deployer : ${deployer.address}`);
  console.log(`  Network  : ${conn.networkName}\n`);

  // ── 1. Orchestrator ────────────────────────────────────────────────────
  const OrchestratorFactory = await eth.getContractFactory("Orchestrator");
  const orchestrator = await OrchestratorFactory.deploy();
  await orchestrator.waitForDeployment();
  const orchestratorAddr = await orchestrator.getAddress();
  console.log(`✅  Orchestrator   : ${orchestratorAddr}`);

  // ── 2. ECDSAValidator ──────────────────────────────────────────────────
  const ECDSAValidatorFactory = await eth.getContractFactory("ECDSAValidator");
  const ecdsaValidator = await ECDSAValidatorFactory.deploy();
  await ecdsaValidator.waitForDeployment();
  const ecdsaValidatorAddr = await ecdsaValidator.getAddress();
  console.log(`✅  ECDSAValidator  : ${ecdsaValidatorAddr}`);

  // ── 3. BatchExecutor ───────────────────────────────────────────────────
  const BatchExecutorFactory = await eth.getContractFactory("BatchExecutor");
  const batchExecutor = await BatchExecutorFactory.deploy();
  await batchExecutor.waitForDeployment();
  const batchExecutorAddr = await batchExecutor.getAddress();
  console.log(`✅  BatchExecutor   : ${batchExecutorAddr}`);

  // ── 4. Bootstrap ───────────────────────────────────────────────────────
  const BootstrapFactory = await eth.getContractFactory("Bootstrap");
  const bootstrap = await BootstrapFactory.deploy();
  await bootstrap.waitForDeployment();
  const bootstrapAddr = await bootstrap.getAddress();
  console.log(`✅  Bootstrap       : ${bootstrapAddr}`);

  // ── Summary ────────────────────────────────────────────────────────────
  console.log(`
┌─────────────────────────────────────────────────────────────────────┐
│  EIP-7702 Modular Account — Deployment Summary                      │
├──────────────────────────┬──────────────────────────────────────────┤
│  Contract                │  Address                                 │
├──────────────────────────┼──────────────────────────────────────────┤
│  Orchestrator            │  ${orchestratorAddr}  │
│  ECDSAValidator          │  ${ecdsaValidatorAddr}  │
│  BatchExecutor           │  ${batchExecutorAddr}  │
│  Bootstrap               │  ${bootstrapAddr}  │
└──────────────────────────┴──────────────────────────────────────────┘

Next steps (EIP-7702 bootstrap):
  1. Sign EIP-7702 auth: { address: "${orchestratorAddr}", ... }
  2. Call Bootstrap.bootstrap(
       yourEOA,
       ownerAddress,
       ["${ecdsaValidatorAddr}"],
       [abi.encode(ownerAddress)],
       ["${batchExecutorAddr}"],
       ["0x"]
     );
`);
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
