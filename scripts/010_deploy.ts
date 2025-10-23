import { ethers, network, upgrades } from "hardhat";
import {
  isContractDeployed,
  deployContract,
  saveDeployment,
  askQuestion,
} from "./utils";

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

  //1、部署 Wjy 合约
  let wjyAddress = isContractDeployed(networkname, "Wjy");
  let wjy = await deployContract(networkname, "Wjy", wjyAddress, [
    adminAddress,
  ]);
  wjyAddress = wjy.target.toString();
  console.log("✅ Wjy合约所有者：", adminAddress);
  console.log("✅ Wjy合约部署以及初始化--完成\n");

  //2、部署 Nemo 合约
  let nemoAddress = isContractDeployed(networkname, "Nemo");
  let nemo = await deployContract(networkname, "Nemo", nemoAddress, [
    adminAddress,
  ]);
  nemoAddress = nemo.target.toString();
  console.log("✅ Nemo合约所有者：", adminAddress);
  console.log("✅ Nemo合约部署以及初始化--完成\n");

  //3、部署 NemoStake合约
  let NemoStakeProxy;
  let NemoStakeProxyAddress = isContractDeployed(networkname, "NemoStakeProxy");
  if (NemoStakeProxyAddress) {
    console.log(`⚠️ NemoStakeProxy已存在部署：${NemoStakeProxyAddress}`);
    NemoStakeProxy = await ethers.getContractAt(
      "NemoStake",
      NemoStakeProxyAddress
    );
  } else {
    let startBlock = await askQuestion("奖励开始区块？(默认值：100): ");
    if (!startBlock) {
      startBlock = "100";
    }
    // 验证输入必须是正整数
    if (!/^[1-9]\d*$/.test(startBlock)) {
      throw new Error("奖励开始区块必须是正整数！");
    }

    let endBlock = await askQuestion("奖励结束区块？(默认值：100000000): ");
    if (!endBlock) {
      endBlock = "100000000";
    }
    // 验证输入必须是正整数
    if (!/^[1-9]\d*$/.test(endBlock)) {
      throw new Error("奖励结束区块必须是正整数！");
    }

    let nmcPerBlock = await askQuestion(
      "每区块奖励代币数量？(默认值：3000000000000000000): "
    );
    if (!nmcPerBlock) {
      nmcPerBlock = "3000000000000000000";
    }
    // 验证输入必须是正整数
    if (!/^[1-9]\d*$/.test(nmcPerBlock)) {
      throw new Error("每区块奖励代币数量必须是正整数！");
    }

    const NemoStake = await ethers.getContractFactory("NemoStake");
    NemoStakeProxy = await upgrades.deployProxy(
      NemoStake,
      [nemoAddress, startBlock, endBlock, nmcPerBlock],
      {
        initializer: "initialize",
        kind: "uups", //默认是transparent
      }
    );
    NemoStakeProxyAddress = await NemoStakeProxy.getAddress();
  }
  //保存部署地址
  await saveDeployment(networkname, {
    NemoStakeProxy: NemoStakeProxyAddress,
  });
  console.log("✅ NemoStake合约所有者：", deployerAddress);

  console.log("✅ NemoStake合约部署以及初始化--完成\n");

  //4、转移奖励代币给代理合约地址
  let nemoStakeProxyBalance = await nemo.balanceOf(NemoStakeProxyAddress);
  if (!nemoStakeProxyBalance) {
    const tx = await nemo
      .connect(admin)
      .transfer(NemoStakeProxyAddress, ethers.parseEther("100000"));
    console.log("转移奖励代币给代理合约地址交易已发送，交易哈希:", tx.hash);
    const receipt = await tx.wait();
    console.log(
      "转移奖励代币给代理合约地址交易已确认，区块号:",
      receipt?.blockNumber
    );
    nemoStakeProxyBalance = await nemo.balanceOf(NemoStakeProxyAddress);
  }
  console.log("✅ Nemo合约余额：", nemoStakeProxyBalance);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
