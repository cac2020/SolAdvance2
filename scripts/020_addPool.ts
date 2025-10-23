import { ethers, network } from "hardhat";
import { isContractDeployed, deployContract } from "./utils";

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

  let wjyAddress = isContractDeployed(networkname, "Wjy");
  if (!wjyAddress) {
    throw new Error("Wjy合约未部署");
  }

  let NemoStakeProxy;
  let NemoStakeProxyAddress = isContractDeployed(networkname, "NemoStakeProxy");
  if (!NemoStakeProxyAddress) {
    throw new Error("NemoStake合约未部署");
  }
  NemoStakeProxy = await ethers.getContractAt(
    "NemoStake",
    NemoStakeProxyAddress
  );

  //ETH Pool
  const tx = await NemoStakeProxy.addPool(
    ethers.ZeroAddress,
    600n,
    ethers.parseEther("1"),
    10n,
    false
  );
  console.log("添加ETH池交易已发送，交易哈希:", tx.hash);
  const receipt = await tx.wait();
  console.log("添加ETH池交易已确认，区块号:", receipt?.blockNumber);

  //Wjy Pool
  const tx2 = await NemoStakeProxy.addPool(
    wjyAddress,
    400n,
    ethers.parseEther("1000"),
    10n,
    false
  );
  console.log("添加Wjy池交易已发送，交易哈希:", tx2.hash);
  const receipt2 = await tx2.wait();
  console.log("添加Wjy池交易已确认，区块号:", receipt2?.blockNumber);

  console.log("\n✅ 添加池子以及初始化--完成");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
