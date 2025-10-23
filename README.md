# SolAdvance2

## 安装
```shell
yarn install
```

## 运行测试
```shell
forge test
```

## 运行部署
```shell
hh run ./scripts/010_deploy.ts --network sepolia
```

## 添加质押池
```shell
hh run ./scripts/020_addPool.ts --network sepolia
```

## 更新区块奖励起始区块
```shell
hh run ./scripts/030_add_oper.ts --network sepolia
```

## 存入质押代币wjy
```shell
hh run ./scripts/040_deposit.ts --network sepolia
```

## 验证合约
```shell
hh run ./scripts/100_verify.ts --network sepolia
```

## 合约部署地址
./scripts/deployed.json