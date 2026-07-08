import hardhatEthers from "@nomicfoundation/hardhat-ethers";
import hardhatNodeTestRunner from "@nomicfoundation/hardhat-node-test-runner";
import path from "path";
import { fileURLToPath } from "url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const soljsonPath = path.join(__dirname, "node_modules", "solc", "soljson.js");

export default {
  plugins: [hardhatEthers, hardhatNodeTestRunner],
  solidity: {
    compilers: [
      {
        version: "0.8.35",
        path: soljsonPath,
        settings: {
          optimizer: {
            enabled: true,
            runs: 200,
          },
        },
      },
    ],
  },
};
