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

  //wjy合约
  let wjyAddress = isContractDeployed(networkname, "Wjy");
  let wjy = await deployContract(networkname, "Wjy", wjyAddress, [
    adminAddress,
  ]);
  wjyAddress = wjy.target.toString();

  //NemoStakeProxy合约
  let NemoStakeProxy;
  let NemoStakeProxyAddress = isContractDeployed(networkname, "NemoStakeProxy");
  if (!NemoStakeProxyAddress) {
    throw new Error("NemoStake合约未部署");
  }
  NemoStakeProxy = await ethers.getContractAt(
    "NemoStake",
    NemoStakeProxyAddress
  );

  //存入质押代币wjy
  //先授权
  const tx = await wjy
    .connect(admin)
    .approve(NemoStakeProxyAddress, ethers.parseEther("10000"));
  console.log("授权wjy 已发送，交易哈希:", tx.hash);
  const receipt = await tx.wait();
  const allowance = await wjy.allowance(adminAddress, NemoStakeProxyAddress);
  console.log(
    "授权wjy 已确认，区块号:",
    receipt?.blockNumber,
    "，授权额度：",
    allowance
  );

  //后存入 （admin授权 发起质押）
  const tx1 = await NemoStakeProxy.connect(admin).deposit(
    1n,
    ethers.parseEther("10000")
  );
  console.log("质押wjy，交易哈希:", tx1.hash);
  const receipt1 = await tx1.wait();
  console.log("质押wjy交易已确认，区块号:", receipt1?.blockNumber);

  console.log("\n✅ 质押wjy--完成");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
