import { ethers, network } from "hardhat";
import { isContractDeployed, askQuestion } from "./utils";

async function main() {
  const networkname = network.name;
  const [deployer, admin] = await ethers.getSigners();
  const deployerAddress = await deployer.getAddress();
  const adminAddress = await admin.getAddress();

  //只读查询（余额、状态、常量等） 不需要等待交易确认
  console.log("🚀 当前网络:", networkname);
  console.log(
    "👤 部署账户:",
    deployerAddress,
    "💰 账户余额:",
    (await deployer.provider.getBalance(deployerAddress)).toString()
  );
  console.log(
    "👤 管理员账户:",
    adminAddress,
    "💰 账户余额:",
    (await admin.provider.getBalance(adminAddress)).toString()
  );

  let NemoStakeProxy;
  let NemoStakeProxyAddress = isContractDeployed(networkname, "NemoStakeProxy");
  if (!NemoStakeProxyAddress) {
    throw new Error("NemoStake合约未部署");
  }
  NemoStakeProxy = await ethers.getContractAt(
    "NemoStake",
    NemoStakeProxyAddress
  );

  const blockNumber = await ethers.provider.getBlockNumber();
  //sepolia 9470001
  let startBlock = await askQuestion(
    "输入奖励开始区块（当前区块高度 " + blockNumber + "）："
  );
  if (
    !startBlock ||
    !/^[1-9]\d*$/.test(startBlock) ||
    parseInt(startBlock) <= blockNumber
  ) {
    throw new Error("奖励开始区块必须是正整数且要大于当前区块！" + blockNumber);
  }
  const tx = await NemoStakeProxy.setStartBlock(startBlock);
  console.log("更新奖励其实区块交易已发送，交易哈希:", tx.hash);
  const receipt = await tx.wait();
  console.log("更新奖励其实区块交易已确认，区块号:", receipt?.blockNumber);

  console.log("\n✅ 更新奖励其实区块交易--完成");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
