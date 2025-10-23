import { ethers, network, run, upgrades } from "hardhat";
import { isContractDeployed, deployContract, askQuestion } from "./utils";

async function main() {
  const networkname = network.name;
  const [deployer, admin] = await ethers.getSigners();
  const deployerAddress = await deployer.getAddress();
  const adminAddress = await admin.getAddress();
  console.log("🚀 当前网络:", networkname);

  // 等待区块确认后再验证（建议至少5个确认）
  //await new Promise((r) => setTimeout(r, 60000));

  //1、验证Wjy 合约
  //命令行验证：hh verify --network sepolia 0x7E7B20DCe5a4a91530387E9bEF965596E42F59df 0x5f55Fd9F910976F4905cBc897E36f6B53b1e815B
  console.log("🚀 Wjy 开始验证合约...");
  let WjyAddress = isContractDeployed(networkname, "Wjy");
  if (!WjyAddress) {
    throw new Error("Wjy合约未部署，请先部署");
  }
  await run("verify:verify", {
    address: WjyAddress,
    constructorArguments: [adminAddress],
    contract: "contracts/Wjy.sol:Wjy",
  });
  console.log("✅ Wjy 合约已验证 on Etherscan!\n");

  //2、验证Nemo 合约
  //命令行验证：hh verify --network sepolia 0x4e5C453d149bD645ED2172F86c1b83B38A02bD15 0x5f55Fd9F910976F4905cBc897E36f6B53b1e815B
  console.log("🚀 Nemo 开始验证合约...");
  let NemoAddress = isContractDeployed(networkname, "Nemo");
  if (!NemoAddress) {
    throw new Error("Nemo合约未部署，请先部署");
  }
  await run("verify:verify", {
    address: NemoAddress,
    constructorArguments: [adminAddress],
    contract: "contracts/Nemo.sol:Nemo",
  });
  console.log("✅ Nemo 合约已验证 on Etherscan!\n");

  //3、验证NemoStake 合约
  //Etherscan 只需要验证 逻辑合约 代理合约不需要验证
  //命令行验证：hh verify --network sepolia --contract contracts/NFTAuctionFactory.sol:NFTAuctionFactory 实现合约地址
  console.log("🚀 NemoStakeProxy 开始验证合约...");
  let NemoStakeProxyAddress = isContractDeployed(networkname, "NemoStakeProxy");
  if (!NemoStakeProxyAddress) {
    throw new Error("NemoStakeProxy合约未部署，请先部署");
  }
  console.log("🚀 NemoStakeProxy 代理合约地址：", NemoStakeProxyAddress);
  //查询逻辑合约
  const implAddress = await upgrades.erc1967.getImplementationAddress(
    NemoStakeProxyAddress
  );
  console.log("🚀 NemoStakeProxy 逻辑合约地址：", implAddress);
  //验证逻辑合约
  await run("verify:verify", {
    address: implAddress,
    constructorArguments: [],
    contract: "contracts/NemoStake.sol:NemoStake",
  });
  console.log("✅ NemoStake 合约已验证 on Etherscan!\n");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
