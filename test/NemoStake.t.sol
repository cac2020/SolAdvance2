// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";

import {NemoStake} from "../contracts/NemoStake.sol";
import {Wjy} from "../contracts/Wjy.sol";
import {Nemo} from "../contracts/Nemo.sol";

contract NemoStakeTest is Test {
    NemoStake public stake;
    Wjy public wjy;
    Nemo public nemo;

    address user1 = makeAddr("user1");

    function setUp() public {
        wjy = new Wjy(address(this));
        nemo = new Nemo(user1);
        stake = new NemoStake();
        stake.initialize(nemo, 100, 1000_000_00, 3000_000_000_000_000_000);
        vm.prank(user1);
        bool success = nemo.transfer(address(stake), 100_000 * 10 ** 18);
        assertTrue(success);
    }

    // ************************************** Admin function test **************************************
    function test_setNemo() public {
        assertEq(address(stake.nemo()), address(nemo));

        vm.expectEmit(true, false, false, true);
        emit NemoStake.SetNemo(wjy);
        stake.setNemo(wjy);

        assertEq(address(stake.nemo()), address(wjy));
    }

    function test_pauseWithdraw() public {
        //校验初始值
        assertFalse(stake.withdrawPaused());

        //抛出事件
        vm.expectEmit(false, false, false, false);
        emit NemoStake.PauseWithdraw();
        stake.pauseWithdraw();

        //校验结果
        assertTrue(stake.withdrawPaused());

        //校验revert抛出错误
        vm.expectRevert("withdraw has been already paused");
        stake.pauseWithdraw();
    }

    function test_unpauseWithdraw() public {
        //校验初始值
        assertFalse(stake.withdrawPaused());

        //校验revert抛出错误
        vm.expectRevert("withdraw has been already unpaused");
        stake.unpauseWithdraw();

        //状态改为暂停
        stake.pauseWithdraw();
        assertTrue(stake.withdrawPaused());

        //校验：恢复
        vm.expectEmit(false, false, false, false);
        emit NemoStake.UnpauseWithdraw();
        stake.unpauseWithdraw();
        assertFalse(stake.withdrawPaused());
    }

    function test_pauseClaim() public {
        //校验初始值
        assertFalse(stake.claimPaused());

        //抛出事件
        vm.expectEmit(false, false, false, false);
        emit NemoStake.PauseClaim();
        stake.pauseClaim();

        //校验结果
        assertTrue(stake.claimPaused());

        //校验revert抛出错误
        vm.expectRevert("claim has been already paused");
        stake.pauseClaim();
    }

    function test_unpauseClaim() public {
        //校验初始值
        assertFalse(stake.claimPaused());

        //校验revert抛出错误
        vm.expectRevert("claim has been already unpaused");
        stake.unpauseClaim();

        //状态改为暂停
        stake.pauseClaim();
        assertTrue(stake.claimPaused());

        //校验：恢复
        vm.expectEmit(false, false, false, false);
        emit NemoStake.UnpauseClaim();
        stake.unpauseClaim();
        assertFalse(stake.claimPaused());
    }

    function test_setStartBlock() public {
        //校验初始值
        assertEq(stake.startBlock(), 100);

        //校验revert
        vm.expectRevert("start block must be smaller than end block");
        stake.setStartBlock(100000001);

        //检验事件和结果
        vm.expectEmit(true, false, false, false);
        emit NemoStake.SetStartBlock(200);
        stake.setStartBlock(200);
        assertEq(stake.startBlock(), 200);
    }

    function test_setEndBlock() public {
        //校验初始值
        assertEq(stake.endBlock(), 100000000);

        //校验revert
        vm.expectRevert("start block must be smaller than end block");
        stake.setEndBlock(99);

        //检验事件和结果
        vm.expectEmit(true, false, false, false);
        emit NemoStake.SetEndBlock(100000001);
        stake.setEndBlock(100000001);
        assertEq(stake.endBlock(), 100000001);
    }

    function test_setNmcPerBlock() public {
        //初始值
        assertEq(stake.nmcPerBlock(), 3000_000_000_000_000_000);

        //校验 revert
        vm.expectRevert("invalid parameter");
        stake.setNmcPerBlock(0);

        //校验event
        vm.expectEmit(true, false, false, false);
        emit NemoStake.SetNmcPerBlock(2000_000_000_000_000_000);
        stake.setNmcPerBlock(2000_000_000_000_000_000);
        assertEq(stake.nmcPerBlock(), 2000_000_000_000_000_000);
    }

    function test_addPoolWhenRevert() public {
        //校验第一额池子质押代币地址是0x0
        vm.expectRevert("invalid staking token address");
        stake.addPool(address(wjy), 100, 100, 100, true);
        vm.expectRevert("invalid withdraw locked blocks");
        stake.addPool(address(0x0), 100, 100, 0, true);

        //校验是否已结束
        vm.roll(30);
        //console.log(block.number);
        stake.setStartBlock(block.number - 2);
        stake.setEndBlock(block.number - 1);
        vm.expectRevert("Already ended");
        stake.addPool(address(0x0), 100, 100, 10, true);
        stake.setEndBlock(100000000);
        stake.setStartBlock(100);

        //revert校验
        //再次添加
        stake.addPool(address(0x0), 100, 100, 10, true);
        vm.expectRevert(" staking token address is already in pool");
        stake.addPool(address(0x0), 100, 100, 10, true);
    }

    function test_addPool() public {
        //添加第一个池子是ETH
        address _stTokenAddress = address(0x0);
        uint256 _poolWeight = 600;
        uint256 _minDepositAmount = 1 ether;
        uint256 _unstakeLockedBlocks = 10;
        bool _withUpdate = true;
        uint256 _lastRewardBlock = block.number > stake.startBlock()
            ? block.number
            : stake.startBlock();

        //校验事件
        vm.expectEmit(true, true, true, true);
        emit NemoStake.AddPool(
            _stTokenAddress,
            _poolWeight,
            _lastRewardBlock,
            _minDepositAmount,
            _unstakeLockedBlocks
        );
        stake.addPool(
            _stTokenAddress,
            _poolWeight,
            _minDepositAmount,
            _unstakeLockedBlocks,
            _withUpdate
        );
        //校验结果
        (
            address stTokenAddress,
            uint256 poolWeight,
            uint256 lastRewardBlock,
            uint256 accNemoPerStake,
            uint256 stTokenAmount,
            uint256 minDepositAmount,
            uint256 unstakeLockedBlocks
        ) = stake.pool(0);

        assertEq(stTokenAddress, _stTokenAddress);
        assertEq(poolWeight, _poolWeight);
        assertEq(lastRewardBlock, _lastRewardBlock);
        assertEq(accNemoPerStake, 0);
        assertEq(stTokenAmount, 0);
        assertEq(minDepositAmount, _minDepositAmount);
        assertEq(unstakeLockedBlocks, _unstakeLockedBlocks);

        //添加第二个池子是Wjy代币
        address _stTokenAddress1 = address(wjy);
        uint256 _poolWeight1 = 400;
        uint256 _minDepositAmount1 = 1000 * 10 ** 18;
        uint256 _unstakeLockedBlocks1 = 10;
        uint256 _lastRewardBlock1 = block.number > stake.startBlock()
            ? block.number
            : stake.startBlock();
        stake.addPool(
            _stTokenAddress1,
            _poolWeight1,
            _minDepositAmount1,
            _unstakeLockedBlocks1,
            true
        );
        (
            address stTokenAddress1,
            uint256 poolWeight1,
            uint256 lastRewardBlock1,
            uint256 accNemoPerStake1,
            uint256 stTokenAmount1,
            uint256 minDepositAmount1,
            uint256 unstakeLockedBlocks1
        ) = stake.pool(1);
        assertEq(stTokenAddress1, _stTokenAddress1);
        assertEq(poolWeight1, _poolWeight1);
        assertEq(lastRewardBlock1, _lastRewardBlock1);
        assertEq(accNemoPerStake1, 0);
        assertEq(stTokenAmount1, 0);
        assertEq(minDepositAmount1, _minDepositAmount1);
        assertEq(unstakeLockedBlocks1, _unstakeLockedBlocks1);
    }

    function test_updatePoolInfo() public {
        //初始化pool 校验初始值
        test_addPool();
        (
            ,
            ,
            ,
            ,
            ,
            uint256 minDepositAmount,
            uint256 unstakeLockedBlocks
        ) = stake.pool(0);
        assertEq(minDepositAmount, 1 ether);
        assertEq(unstakeLockedBlocks, 10);
        //更新pool
        vm.expectEmit(true, true, true, false);
        emit NemoStake.UpdatePoolInfo(0, 2 ether, 20);
        stake.updatePool(0, 2 ether, 20);
        (, , , , , minDepositAmount, unstakeLockedBlocks) = stake.pool(0);
        assertEq(minDepositAmount, 2 ether);
        assertEq(unstakeLockedBlocks, 20);
    }

    function test_setPoolWeight() public {
        //初始化pool
        test_addPool();
        (, uint256 poolWeight, , , , , ) = stake.pool(0);
        assertEq(poolWeight, 600);

        //设置pool权重
        vm.expectEmit(true, true, false, true);
        emit NemoStake.SetPoolWeight(0, 500, 900);
        stake.setPoolWeight(0, 500, false);
        (, poolWeight, , , , , ) = stake.pool(0);
        assertEq(poolWeight, 500);
        assertEq(stake.totalPoolWeight(), 900);

        //revert 校验
        vm.expectRevert("invalid pool weight");
        stake.setPoolWeight(0, 0, false);
    }

    // ************************************** QUERY FUNCTION **************************************

    function test_poolLength() public {
        //初始值
        assertEq(stake.poolLength(), 0);

        //加到池子里
        test_addPool();
        assertEq(stake.poolLength(), 2);
    }

    function test_getMultiplier() public {
        vm.expectRevert("invalid block");
        stake.getMultiplier(200, 100);

        //校验返回值
        assertEq(stake.getMultiplier(100, 200), 100 * 3 * 10 ** 18);
        assertEq(stake.getMultiplier(100, 500), 400 * 3 * 10 ** 18);
        //修改 nmcPerBlock
        stake.setNmcPerBlock(2 * 10 ** 18);
        assertEq(stake.getMultiplier(100, 200), 100 * 2 * 10 ** 18);
        assertEq(stake.getMultiplier(100, 500), 400 * 2 * 10 ** 18);
    }

    function test_pendingNemo() public {
        test_addPool();
        assertEq(stake.pendingNemo(0, address(this)), 0);
    }

    function test_pendingNemoByBlockNumber() public {
        //初始化池子
        test_depositEth();

        // (
        //     ,
        //     uint256 poolWeight,
        //     uint256 lastRewardBlock,
        //     uint256 accNemoPerStake,
        //     uint256 stTokenAmount,
        //     ,

        // ) = stake.pool(0);
        // console2.log(
        //     poolWeight,
        //     lastRewardBlock,
        //     accNemoPerStake,
        //     stTokenAmount
        // );

        vm.roll(200);
        //accNemoPerStake = (200-100)*3*10**18  * 600 / 1000 * 1 ether / (1000 * 1 ether) = 0.18 * 10 ** 18
        //(user_.stAmount * accNemoPerStake) /  (1 ether) - user_.finishedNemo + user_.pendingNemo = 180*10**18
        assertEq(
            stake.pendingNemoByBlockNumber(0, address(this), 200),
            180 * 10 ** 18
        );
    }

    function assemblePoolAndDeposit() public {
        stake.addPool(address(0x0), 600, 1 ether, 10, false);
        vm.deal(address(this), 10000 ether);
        (bool success, ) = address(stake).call{value: 1000 ether}(
            abi.encodeWithSignature("depositEth()")
        );
        assertTrue(success);
        stake.addPool(address(wjy), 400, 1000 * 10 ** 18, 10, false);
        wjy.approve(address(stake), 10000 * 10 ** 18); //wjy将当前测试合约（address(this)）给stake合约授权一定额度
        stake.deposit(1, 10000 * 10 ** 18);
    }

    function test_stakingBalance() public {
        assemblePoolAndDeposit();
        assertEq(stake.stakingBalance(0, address(this)), 1000 ether);
        assertEq(stake.stakingBalance(1, address(this)), 10000 * 10 ** 18);
    }

    function test_withdrawAmount() public {
        assemblePoolAndDeposit();
        stake.unstake(0, 200 ether);
        vm.roll(11);
        (uint256 requestAmount, uint256 pendingWithdrawAmount) = stake
            .withdrawAmount(0, address(this));
        assertEq(requestAmount, 200 ether);
        assertEq(pendingWithdrawAmount, 200 ether);
    }

    // ************************************** PUBLIC FUNCTION **************************************

    function test_updatePool() public {
        assemblePoolAndDeposit();
        (, , uint256 lastRewardBlock, uint256 accNemoPerStake, , , ) = stake
            .pool(0);
        assertEq(lastRewardBlock, 100);
        assertEq(accNemoPerStake, 0);

        vm.roll(200);
        //100 * 3*10**18  * 0.6 * 1 ether / (1000 * 1 ether) = 0.18*10**18
        vm.expectEmit(true, true, false, true);
        emit NemoStake.UpdatePool(0, 200, 180 * 10 ** 18);
        stake.updatePool(0);
        //校验结果
        (, , lastRewardBlock, accNemoPerStake, , , ) = stake.pool(0);
        assertEq(lastRewardBlock, 200);
        //console2.log(accNemoPerStake);
        assertEq(accNemoPerStake, 18 * 10 ** 16);
    }

    function test_massUpdatePools() public {
        assemblePoolAndDeposit();

        vm.roll(200);
        stake.massUpdatePools();

        //校验
        (, , uint256 lastRewardBlock, uint256 accNemoPerStake, , , ) = stake
            .pool(0);
        assertEq(lastRewardBlock, 200);
        assertEq(accNemoPerStake, 18 * 10 ** 16);
        (, , lastRewardBlock, accNemoPerStake, , , ) = stake.pool(1);
        assertEq(lastRewardBlock, 200);
        //100 * 3*10**18  * 0.4 * 1 ether / (10000 * 1 ether) = 0.012*10**18
        assertEq(accNemoPerStake, 12 * 10 ** 15);
    }

    function test_depositEthWhenRevert() public {
        //初始化pool
        test_addPool();
        vm.deal(address(this), 10000 ether);

        //revert
        vm.expectRevert("deposit amount is too small");
        (bool success, ) = address(stake).call{value: 0.5 ether}(
            abi.encodeWithSignature("depositEth()")
        );
        //console.log(success);这里success=true  被expectRevert捕获了revert
        assertTrue(success);
    }

    function test_depositEth() public {
        //初始化pool
        test_addPool();
        vm.deal(address(this), 10000 ether);

        //质押1000 ether
        vm.expectEmit(true, true, false, true);
        emit NemoStake.Deposit(address(this), 0, 1000 ether);
        (bool success, bytes memory data) = address(stake).call{
            value: 1000 ether
        }(abi.encodeWithSignature("depositEth()"));
        if (!success) {
            string memory reason = abi.decode(data, (string));
            console2.log(reason);
        }
        assertTrue(success);

        //校验结果
        //验证池子质押token数量
        (, , , , uint256 stTokenAmount, , ) = stake.pool(0);
        assertEq(stTokenAmount, 1000 ether);
        //验证用户信息
        //注意这里涉及到一个知识点：stake.user()解构只返回了3个参数，而User结构体有四个参数 这是为什么？
        //因为第四个参数是引用类型（没有明确的存储位置），不能直接解构
        (uint256 stAmount, uint256 finishedNemo, uint256 pendingNemo) = stake
            .user(0, address(this));
        assertEq(stAmount, 1000 ether);
        assertEq(finishedNemo, 0);
        assertEq(pendingNemo, 0);
    }

    function test_depositWhenRevert() public {
        //初始化pool
        test_addPool();

        //revert
        vm.expectRevert("deposit not support ETH staking");
        stake.deposit(0, 1000 * 10 ** 18);
        vm.expectRevert("deposit amount is too small");
        stake.deposit(1, 999 * 10 ** 18);
    }

    function test_deposit() public {
        //初始化pool
        test_addPool();
        wjy.approve(address(stake), 10000 * 10 ** 18); //授权给使用者

        vm.expectEmit(true, true, false, true);
        emit NemoStake.Deposit(address(this), 1, 10000 * 10 ** 18);
        stake.deposit(1, 10000 * 10 ** 18);

        //校验结果
        (, , , , uint256 stTokenAmount, , ) = stake.pool(1);
        assertEq(stTokenAmount, 10000 * 10 ** 18);
        (uint256 stAmount, uint256 finishedNemo, uint256 pendingNemo) = stake
            .user(1, address(this));
        assertEq(stAmount, 10000 * 10 ** 18);
        assertEq(finishedNemo, 0);
        assertEq(pendingNemo, 0);
    }

    function test_unstake() public {
        assemblePoolAndDeposit();
        vm.roll(200);

        //revert
        vm.expectRevert("Not enough staking token balance");
        stake.unstake(0, 2000 ether);

        //emit
        vm.expectEmit(true, true, false, true);
        emit NemoStake.RequestUnstake(address(this), 0, 200 ether);
        stake.unstake(0, 200 ether);

        //校验结果
        (, , , , uint256 stTokenAmount, , ) = stake.pool(0);
        assertEq(stTokenAmount, 800 ether);
        (uint256 stAmount, uint256 finishedNemo, uint256 pendingNemo) = stake
            .user(0, address(this));
        assertEq(stAmount, 800 ether);
        assertEq(finishedNemo, 144 * 10 ** 18); //800 * 10**18 * 18 * 10**16 / (1 ether) - 0 = 144*10**18
        assertEq(pendingNemo, 180 * 10 ** 18); //1000 * 10**18 * 18 * 10**16 / (1 ether) - 0 = 180*10**18

        (uint256 amount, uint256 unlockBlocks) = stake.getRequestInfo(
            0,
            address(this),
            0
        );
        assertEq(amount, 200 ether);
        assertEq(unlockBlocks, 210); //200+10
    }

    function test_withdraw() public {
        assemblePoolAndDeposit();

        vm.roll(200);
        //unstake ETH
        stake.unstake(0, 200 ether);
        //unstake Wjy
        stake.unstake(1, 2000 * 10 ** 18);

        //提取前账户余额
        uint256 thisBanlanceBefore = address(this).balance; //9000 * 10**18
        uint256 stakeBalanceBefore = address(stake).balance; //1000 * 10**18
        uint256 thisWjyBanlanceBefore = wjy.balanceOf(address(this)); //90000 * 10**18
        uint256 stakeWjyBalanceBefore = wjy.balanceOf(address(stake)); //10000 * 10**18

        // console2.log(address(this).balance);
        // console2.log(address(stake).balance);
        // console2.log(wjy.balanceOf(address(this)));
        // console2.log(wjy.balanceOf(address(stake)));

        //emit
        vm.roll(210);
        vm.expectEmit(true, true, true, true);
        emit NemoStake.Withdraw(address(this), 0, 200 ether, 210);
        stake.withdraw(0);
        vm.expectEmit(true, true, true, true);
        emit NemoStake.Withdraw(address(this), 1, 2000 * 10 ** 18, 210);
        stake.withdraw(1);

        uint256 thisBanlanceAfter = address(this).balance; //9200 * 10**18  转回来 剩余
        uint256 stakeBalanceAfter = address(stake).balance; //800 * 10**18  提款后 剩余
        uint256 thisWjyBanlanceAfter = wjy.balanceOf(address(this)); //92000 * 10**18  转回来 剩余
        uint256 stakeWjyBalanceAfter = wjy.balanceOf(address(stake)); //8000 * 10**18  提款后 剩余

        // console2.log(address(this).balance);
        // console2.log(address(stake).balance);
        // console2.log(wjy.balanceOf(address(this)));
        // console2.log(wjy.balanceOf(address(stake)));

        assertEq(thisBanlanceAfter, thisBanlanceBefore + 200 ether);
        assertEq(stakeBalanceAfter, stakeBalanceBefore - 200 ether);
        assertEq(thisWjyBanlanceAfter, thisWjyBanlanceBefore + 2000 * 10 ** 18);
        assertEq(stakeWjyBalanceAfter, stakeWjyBalanceBefore - 2000 * 10 ** 18);
    }

    function test_claim() public {
        assemblePoolAndDeposit();
        //assertEq(nemo.balanceOf(address(this)), 0);

        vm.roll(200);
        vm.expectEmit(true, true, false, true);
        emit NemoStake.Claim(address(this), 0, 180 * 10 ** 18);
        stake.claim(0);
        assertEq(nemo.balanceOf(address(this)), 180 * 10 ** 18);
        (, uint256 finishedNemo, uint256 pendingNemo) = stake.user(
            0,
            address(this)
        );
        assertEq(finishedNemo, 180 * 10 ** 18);
        assertEq(pendingNemo, 0);

        stake.claim(1);
        console2.log(nemo.balanceOf(address(this)));
        (, finishedNemo, pendingNemo) = stake.user(1, address(this));
        assertEq(finishedNemo, 120 * 10 ** 18);
        assertEq(pendingNemo, 0);
    }

    //测试withdraw时  转回eth使用
    receive() external payable {}
}
