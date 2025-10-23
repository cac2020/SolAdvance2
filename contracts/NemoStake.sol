// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {AccessControlUpgradeable} from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {ReentrancyGuardUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";

//import {console2} from "forge-std/console2.sol";

/**
 * @title 多代币质押合约
 * @author cac2020
 * @notice 支持ETH 和 ERC20代币（这里使用Wjy代币演示） 质押合约，奖励代币是Nemo代币
 */
contract NemoStake is
    Initializable,
    UUPSUpgradeable,
    PausableUpgradeable,
    AccessControlUpgradeable,
    ReentrancyGuardUpgradeable
{
    using SafeERC20 for IERC20;
    using Math for uint256;

    // ************************************** CONSTANTS **************************************
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE"); //update role
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE"); // admin role
    uint256 public constant ETH_PID = 0; //ETH池 id

    // ************************************** Global Info ************************************
    uint256 public startBlock;
    uint256 public endBlock;
    uint256 public nmcPerBlock;

    bool public withdrawPaused;
    bool public claimPaused;

    IERC20 public nemo;

    uint256 public totalPoolWeight;
    Pool[] public pool;
    mapping(address => bool) public stInPool;

    // pool id => user address => user info
    mapping(uint256 => mapping(address => User)) public user;
    // ************************************** Pool Info **************************************
    struct Pool {
        address stTokenAddress;
        uint256 poolWeight;
        uint256 lastRewardBlock;
        uint256 accNemoPerStake;
        uint256 stTokenAmount;
        uint256 minDepositAmount;
        uint256 unstakeLockedBlocks;
    }
    // ************************************** User Info **************************************
    struct UnstakeRequest {
        uint256 amount;
        uint256 unlockBlocks;
    }
    struct User {
        uint256 stAmount;
        uint256 finishedNemo;
        uint256 pendingNemo;
        UnstakeRequest[] requests;
    }

    // ************************************** EVENT **************************************
    /**
     * @dev event:set Nemo contract address
     * @param nemo nemo token address
     */
    event SetNemo(IERC20 indexed nemo);

    /**
     * @dev event:pause withdraw
     */
    event PauseWithdraw();

    /**
     * @dev event:unpause withdraw
     */
    event UnpauseWithdraw();

    /**
     * @dev event:pause claim
     */
    event PauseClaim();

    /**
     * @dev event:unpause claim
     */
    event UnpauseClaim();

    /**
     * @dev event:set start block
     * @param startBlock start blockNumber
     */
    event SetStartBlock(uint256 indexed startBlock);

    /**
     * @dev envent:set end block
     * @param endBlock end blockNumber
     */
    event SetEndBlock(uint256 indexed endBlock);

    /**
     * @dev event:set nmcPerBlock
     * @param nmcPerBlock the num of NMC reward per block
     */
    event SetNmcPerBlock(uint256 indexed nmcPerBlock);

    /**
     * @dev event:add pool
     * @param stTokenAddress st token address
     * @param poolWeight pool weight
     * @param lastRewardBlock last reward blockNumber
     * @param minDepositAmount min deposit amount
     * @param unstakeLockedBlocks unstake locked blockNumber
     */
    event AddPool(
        address indexed stTokenAddress,
        uint256 indexed poolWeight,
        uint256 indexed lastRewardBlock,
        uint256 minDepositAmount,
        uint256 unstakeLockedBlocks
    );

    /**
     * @dev event:update pool info
     * @param poolId pool id
     * @param minDepositAmount min deposit amount
     * @param unstakeLockedBlocks unstake locked blockNumber
     */
    event UpdatePoolInfo(
        uint256 indexed poolId,
        uint256 indexed minDepositAmount,
        uint256 indexed unstakeLockedBlocks
    );

    /**
     * @dev event:set pool weight
     * @param poolId pool id
     * @param poolWeight pool weight
     * @param totalPoolWeight total pool weight
     */
    event SetPoolWeight(
        uint256 indexed poolId,
        uint256 indexed poolWeight,
        uint256 totalPoolWeight
    );

    /**
     * @dev event:update pool reward info
     * @param poolId pool id
     * @param lastRewardBlock last reward blockNumber
     * @param totalNemo total Nemo reward
     */
    event UpdatePool(
        uint256 indexed poolId,
        uint256 indexed lastRewardBlock,
        uint256 totalNemo
    );

    /**
     * @dev event:user deposit
     * @param user user address
     * @param poolId pool id
     * @param amount deposit amount
     */
    event Deposit(address indexed user, uint256 indexed poolId, uint256 amount);

    /**
     * @dev event:user request unstake
     * @param user user address
     * @param poolId pool id
     * @param amount unstake amount
     */
    event RequestUnstake(
        address indexed user,
        uint256 indexed poolId,
        uint256 amount
    );

    /**
     * @dev event：withdraw
     * @param user user address
     * @param poolId pool id
     * @param amount the num of withdraw
     * @param blockNumber the block number of withdraw
     */
    event Withdraw(
        address indexed user,
        uint256 indexed poolId,
        uint256 amount,
        uint256 indexed blockNumber
    );

    /**
     * @dev event:claim NMC reward
     * @param user user address
     * @param poolId pool id
     * @param nmcReward the num of NMC reward
     */
    event Claim(
        address indexed user,
        uint256 indexed poolId,
        uint256 nmcReward
    );

    // ************************************** MODIFIER **************************************
    modifier checkPid(uint256 _pid) {
        require(_pid < pool.length, "invalid pid");
        _;
    }

    modifier whenNotClaimPaused() {
        require(!claimPaused, "claim is paused");
        _;
    }

    modifier whenNotWithdrawPaused() {
        require(!withdrawPaused, "withdraw is paused");
        _;
    }

    // ************************************** Init function **************************************
    /// @custom:oz-upgrades-unsafe-allow constructor
    // constructor() {
    //       加上这个  测试脚本不方便初始化
    //     _disableInitializers();
    // }

    function initialize(
        IERC20 _nemo,
        uint256 _startBlock,
        uint256 _endBlock,
        uint256 _nmcPerBlock
    ) public initializer {
        require(
            _startBlock <= _endBlock && _nmcPerBlock > 0,
            "invalid parameters"
        );

        __AccessControl_init();
        __Pausable_init();
        __UUPSUpgradeable_init();
        __ReentrancyGuard_init();
        //授权 部署者 超级管理员、管理员、升级角色
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(UPGRADER_ROLE, msg.sender);
        _grantRole(ADMIN_ROLE, msg.sender);

        setNemo(_nemo);

        startBlock = _startBlock;
        endBlock = _endBlock;
        nmcPerBlock = _nmcPerBlock;
    }

    /**
     * @dev upgrade authorization check
     * @param newImplementation new implementation address
     */
    function _authorizeUpgrade(
        address newImplementation
    ) internal virtual override onlyRole(UPGRADER_ROLE) {}

    // ************************************** ADMIN FUNCTION **************************************
    /**
     * @notice Set Nemo token address.
     * @param _nemo Nemo token address
     */
    function setNemo(IERC20 _nemo) public onlyRole(ADMIN_ROLE) {
        nemo = _nemo;
        emit SetNemo(_nemo);
    }

    /**
     * @notice Pause withdraw.
     */
    function pauseWithdraw() public onlyRole(ADMIN_ROLE) {
        require(!withdrawPaused, "withdraw has been already paused");
        withdrawPaused = true;
        emit PauseWithdraw();
    }

    /**
     * @notice Unpause withdraw.
     */
    function unpauseWithdraw() public onlyRole(ADMIN_ROLE) {
        require(withdrawPaused, "withdraw has been already unpaused");
        withdrawPaused = false;
        emit UnpauseWithdraw();
    }

    /**
     * @notice Pause claim.
     */
    function pauseClaim() public onlyRole(ADMIN_ROLE) {
        require(!claimPaused, "claim has been already paused");
        claimPaused = true;
        emit PauseClaim();
    }

    /**
     * @notice Unpause claim.
     */
    function unpauseClaim() public onlyRole(ADMIN_ROLE) {
        require(claimPaused, "claim has been already unpaused");
        claimPaused = false;
        emit UnpauseClaim();
    }

    /**
     * @notice Update staking start block.
     * @param _startBlock staking start block
     */
    function setStartBlock(uint256 _startBlock) public onlyRole(ADMIN_ROLE) {
        require(
            _startBlock <= endBlock,
            "start block must be smaller than end block"
        );
        startBlock = _startBlock;
        emit SetStartBlock(_startBlock);
    }

    /**
     * @notice Update staking end block.
     * @param _endBlock staking end block
     */
    function setEndBlock(uint256 _endBlock) public onlyRole(ADMIN_ROLE) {
        require(
            startBlock <= _endBlock,
            "start block must be smaller than end block"
        );
        endBlock = _endBlock;
        emit SetEndBlock(_endBlock);
    }

    /**
     * @notice Update the Nemo reward amount per block.
     * @param _nmcPerBlock Nemo reward amount per block
     */
    function setNmcPerBlock(uint256 _nmcPerBlock) public onlyRole(ADMIN_ROLE) {
        require(_nmcPerBlock > 0, "invalid parameter");
        nmcPerBlock = _nmcPerBlock;
        emit SetNmcPerBlock(_nmcPerBlock);
    }

    /**
     * @notice Add a new staking to pool.
     * @param _stTokenAddress staking token address
     * @param _poolWeight pool weight
     * @param _minDepositAmount min deposit amount
     * @param _unstakeLockedBlocks unstake locked blocks
     * @param _withUpdate whether to update pool state immediately
     */
    function addPool(
        address _stTokenAddress,
        uint256 _poolWeight,
        uint256 _minDepositAmount,
        uint256 _unstakeLockedBlocks,
        bool _withUpdate
    ) public onlyRole(ADMIN_ROLE) {
        //check _stTokenAddress already in pool
        require(
            !stInPool[_stTokenAddress],
            " staking token address is already in pool"
        );

        // Default the first pool to be ETH pool, so the first pool must be added with stTokenAddress = address(0x0)
        if (pool.length > 0) {
            require(
                _stTokenAddress != address(0x0),
                "invalid staking token address"
            );
        } else {
            require(
                _stTokenAddress == address(0x0),
                "invalid staking token address"
            );
        }
        // allow the min deposit amount equal to 0
        //require(_minDepositAmount > 0, "invalid min deposit amount");
        require(_unstakeLockedBlocks > 0, "invalid withdraw locked blocks");
        require(block.number < endBlock, "Already ended");

        if (_withUpdate) {
            massUpdatePools();
        }

        uint256 lastRewardBlock = block.number > startBlock
            ? block.number
            : startBlock;
        totalPoolWeight = totalPoolWeight + _poolWeight;

        pool.push(
            Pool({
                stTokenAddress: _stTokenAddress,
                poolWeight: _poolWeight,
                lastRewardBlock: lastRewardBlock,
                accNemoPerStake: 0,
                stTokenAmount: 0,
                minDepositAmount: _minDepositAmount,
                unstakeLockedBlocks: _unstakeLockedBlocks
            })
        );
        stInPool[_stTokenAddress] = true;

        emit AddPool(
            _stTokenAddress,
            _poolWeight,
            lastRewardBlock,
            _minDepositAmount,
            _unstakeLockedBlocks
        );
    }

    /**
     * @notice Update the given pool's info (minDepositAmount and unstakeLockedBlocks).
     * @param _pid pool id
     * @param _minDepositAmount min deposit amount
     * @param _unstakeLockedBlocks unstake locked blocks
     */
    function updatePool(
        uint256 _pid,
        uint256 _minDepositAmount,
        uint256 _unstakeLockedBlocks
    ) public onlyRole(ADMIN_ROLE) checkPid(_pid) {
        pool[_pid].minDepositAmount = _minDepositAmount;
        pool[_pid].unstakeLockedBlocks = _unstakeLockedBlocks;
        emit UpdatePoolInfo(_pid, _minDepositAmount, _unstakeLockedBlocks);
    }

    /**
     * @notice Update the given pool's weight.
     * @param _pid pool id
     * @param _poolWeight pool weight
     * @param _withUpdate whether to update pool state immediately
     */
    function setPoolWeight(
        uint256 _pid,
        uint256 _poolWeight,
        bool _withUpdate
    ) public onlyRole(ADMIN_ROLE) checkPid(_pid) {
        require(_poolWeight > 0, "invalid pool weight");
        if (_withUpdate) {
            massUpdatePools();
        }
        totalPoolWeight = totalPoolWeight - pool[_pid].poolWeight + _poolWeight;
        pool[_pid].poolWeight = _poolWeight;
        emit SetPoolWeight(_pid, _poolWeight, totalPoolWeight);
    }

    // ************************************** QUERY FUNCTION **************************************
    /**
     * @notice Get the length of pool
     */
    function poolLength() external view returns (uint256) {
        return pool.length;
    }

    /**
     * @notice Return reward multiplier over given _from to _to block. [_from, _to)
     * @param _from    From block number (included)
     * @param _to      To block number (exluded)
     */
    function getMultiplier(
        uint256 _from,
        uint256 _to
    ) public view returns (uint256 multiplier) {
        require(_from <= _to, "invalid block");
        if (_from < startBlock) {
            _from = startBlock;
        }
        if (_to > endBlock) {
            _to = endBlock;
        }
        require(_from <= _to, "end block must be greater than start block");
        bool success;
        (success, multiplier) = (_to - _from).tryMul(nmcPerBlock);
        require(success, "multiplier overflow");
    }

    /**
     * @notice Get pending Nemo amount of user in pool
     * @param _pid pool id
     * @param _user user address
     */
    function pendingNemo(
        uint256 _pid,
        address _user
    ) external view checkPid(_pid) returns (uint256) {
        return pendingNemoByBlockNumber(_pid, _user, block.number);
    }

    /**
     * @notice Get pending Nemo amount of user by block number in pool
     * @param _pid pool id
     * @param _user user address
     * @param _blockNumber block number
     */
    function pendingNemoByBlockNumber(
        uint256 _pid,
        address _user,
        uint256 _blockNumber
    ) public view checkPid(_pid) returns (uint256) {
        Pool storage pool_ = pool[_pid];
        User storage user_ = user[_pid][_user];
        uint256 accNemoPerStake = pool_.accNemoPerStake;
        uint256 stSupply = pool_.stTokenAmount;

        if (_blockNumber > pool_.lastRewardBlock && stSupply != 0) {
            uint256 multiplier = getMultiplier(
                pool_.lastRewardBlock,
                _blockNumber
            );
            uint256 nemoForPool = (multiplier * pool_.poolWeight) /
                totalPoolWeight;
            accNemoPerStake =
                accNemoPerStake +
                (nemoForPool * (1 ether)) /
                stSupply;
        }
        return
            (user_.stAmount * accNemoPerStake) /
            (1 ether) -
            user_.finishedNemo +
            user_.pendingNemo;
    }

    /**
     * @notice Get the staking amount of user
     * @param _pid pool id
     * @param _user user address
     */
    function stakingBalance(
        uint256 _pid,
        address _user
    ) external view checkPid(_pid) returns (uint256) {
        return user[_pid][_user].stAmount;
    }

    /**
     * @notice Get the request info
     * @param _pid pool id
     * @param _user user address
     * @param _requestIndex request index
     */
    function getRequestInfo(
        uint256 _pid,
        address _user,
        uint256 _requestIndex
    )
        external
        view
        checkPid(_pid)
        returns (uint256 amount, uint256 unlockBlocks)
    {
        User storage user_ = user[_pid][_user];
        uint256 length = user_.requests.length;
        require(_requestIndex < length, "invalid request index");

        UnstakeRequest storage request_ = user_.requests[_requestIndex];
        return (request_.amount, request_.unlockBlocks);
    }

    /**
     * @notice Get the withdraw amount info, including the locked unstake amount and the unlocked unstake amount
     * @param _pid pool id
     * @param _user user address
     */
    function withdrawAmount(
        uint256 _pid,
        address _user
    )
        public
        view
        checkPid(_pid)
        returns (uint256 requestAmount, uint256 pendingWithdrawAmount)
    {
        User storage user_ = user[_pid][_user];
        for (uint256 i = 0; i < user_.requests.length; i++) {
            if (user_.requests[i].unlockBlocks <= block.number) {
                pendingWithdrawAmount += user_.requests[i].amount;
            }
            requestAmount += user_.requests[i].amount;
        }
    }

    // ************************************** PUBLIC FUNCTION **************************************

    /**
     * @notice Update reward variables of the given pool to be up-to-date.
     * @param _pid pool id
     *
     */
    function updatePool(uint256 _pid) public checkPid(_pid) nonReentrant {
        _updatePool(_pid);
    }

    /**
     * @notice Update reward variables for all pools. Be careful of gas spending!
     * note:massUpdatePools 与 updatePool 如果都加nonReentrant  不能相互调用 会revert ReentrancyGuardReentrantCall
     */
    function massUpdatePools() public nonReentrant {
        uint256 length = pool.length;
        for (uint256 pid = 0; pid < length; pid++) {
            _updatePool(pid);
        }
    }

    /**
     * @notice Deposit staking ETH for Nemo rewards
     */
    function depositEth() public payable whenNotPaused nonReentrant {
        Pool storage pool_ = pool[ETH_PID];
        require(
            pool_.stTokenAddress == address(0x0),
            "invalid staking token address"
        );

        uint256 _amount = msg.value;
        require(
            _amount >= pool_.minDepositAmount,
            "deposit amount is too small"
        );

        _deposit(ETH_PID, _amount);
    }

    /**
     * @notice Deposit staking token for Nemo rewards
     * Before depositing, user needs approve this contract to be able to spend or transfer their staking tokens
     *
     * @param _pid       Id of the pool to be deposited to
     * @param _amount    Amount of staking tokens to be deposited
     */
    function deposit(
        uint256 _pid,
        uint256 _amount
    ) public whenNotPaused checkPid(_pid) nonReentrant {
        require(_pid != 0, "deposit not support ETH staking");
        Pool storage pool_ = pool[_pid];
        require(
            _amount > pool_.minDepositAmount,
            "deposit amount is too small"
        );

        if (_amount > 0) {
            //need approve this contract to be able to spend or transfer their staking tokens
            IERC20(pool_.stTokenAddress).safeTransferFrom(
                msg.sender,
                address(this),
                _amount
            );
        }

        _deposit(_pid, _amount);
    }

    /**
     * @notice Unstake staking tokens
     * @param _pid       Id of the pool to be withdrawn from
     * @param _amount    amount of staking tokens to be withdrawn
     */
    function unstake(
        uint256 _pid,
        uint256 _amount
    ) public whenNotPaused checkPid(_pid) whenNotWithdrawPaused nonReentrant {
        Pool storage pool_ = pool[_pid];
        User storage user_ = user[_pid][msg.sender];

        require(user_.stAmount >= _amount, "Not enough staking token balance");
        _updatePool(_pid);

        uint256 pendingNemo_ = (user_.stAmount * pool_.accNemoPerStake) /
            (1 ether) -
            user_.finishedNemo;

        if (pendingNemo_ > 0) {
            user_.pendingNemo = user_.pendingNemo + pendingNemo_;
        }

        if (_amount > 0) {
            user_.stAmount = user_.stAmount - _amount;
            user_.requests.push(
                UnstakeRequest({
                    amount: _amount,
                    unlockBlocks: block.number + pool_.unstakeLockedBlocks
                })
            );
        }
        pool_.stTokenAmount = pool_.stTokenAmount - _amount;
        user_.finishedNemo =
            (user_.stAmount * pool_.accNemoPerStake) /
            (1 ether);

        emit RequestUnstake(msg.sender, _pid, _amount);
    }

    /**
     * @notice Withdraw the unlock unstake amount
     * @param _pid       Id of the pool to be withdrawn from
     */
    function withdraw(
        uint256 _pid
    ) public whenNotPaused checkPid(_pid) whenNotWithdrawPaused nonReentrant {
        Pool storage pool_ = pool[_pid];
        User storage user_ = user[_pid][msg.sender];

        uint256 pendingWithdraw_;
        uint256 popNum_;
        for (uint256 i = 0; i < user_.requests.length; i++) {
            if (user_.requests[i].unlockBlocks > block.number) {
                break;
            }
            pendingWithdraw_ = pendingWithdraw_ + user_.requests[i].amount;
            popNum_++;
        }

        for (uint256 i = 0; i < user_.requests.length - popNum_; i++) {
            user_.requests[i] = user_.requests[i + popNum_];
        }
        for (uint256 i = 0; i < popNum_; i++) {
            user_.requests.pop();
        }

        if (pendingWithdraw_ > 0) {
            if (pool_.stTokenAddress == address(0x0)) {
                _safeEthTransfer(msg.sender, pendingWithdraw_);
            } else {
                IERC20(pool_.stTokenAddress).safeTransfer(
                    msg.sender,
                    pendingWithdraw_
                );
            }
        }

        emit Withdraw(msg.sender, _pid, pendingWithdraw_, block.number);
    }

    /**
     * @notice Claim Nemo tokens reward
     * @param _pid Id of the pool to be claimed from
     */
    function claim(
        uint256 _pid
    ) public whenNotPaused checkPid(_pid) whenNotClaimPaused nonReentrant {
        Pool storage pool_ = pool[_pid];
        User storage user_ = user[_pid][msg.sender];

        _updatePool(_pid);
        // console2.log("pendingNemo_", user_.stAmount); //1000 * 10**18
        // console2.log("pool_.accNemoPerStake", pool_.accNemoPerStake); //0.18 *10**18
        uint256 pendingNemo_ = (user_.stAmount * pool_.accNemoPerStake) /
            (1 ether) -
            user_.finishedNemo +
            user_.pendingNemo;

        if (pendingNemo_ > 0) {
            user_.pendingNemo = 0;
            _safeNemoTransfer(msg.sender, pendingNemo_);
        }

        user_.finishedNemo =
            (user_.stAmount * pool_.accNemoPerStake) /
            (1 ether);

        emit Claim(msg.sender, _pid, pendingNemo_);
    }

    // ************************************** INTERNAL FUNCTION **************************************

    function _updatePool(uint256 _pid) internal checkPid(_pid) {
        Pool storage pool_ = pool[_pid];
        if (block.number <= pool_.lastRewardBlock) {
            return;
        }
        (bool success1, uint256 totalNemo) = getMultiplier(
            pool_.lastRewardBlock,
            block.number
        ).tryMul(pool_.poolWeight);
        require(success1, "overflow");

        (success1, totalNemo) = totalNemo.tryDiv(totalPoolWeight);
        require(success1, "overflow");

        uint256 stSupply = pool_.stTokenAmount;
        if (stSupply > 0) {
            (bool success2, uint256 totalNemo_) = totalNemo.tryMul(1 ether);
            require(success2, "overflow");

            (success2, totalNemo_) = totalNemo_.tryDiv(stSupply);
            require(success2, "overflow");
            (bool success3, uint256 accNemoPerStake) = pool_
                .accNemoPerStake
                .tryAdd(totalNemo_);
            require(success3, "overflow");
            pool_.accNemoPerStake = accNemoPerStake;
        }
        pool_.lastRewardBlock = block.number;
        emit UpdatePool(_pid, pool_.lastRewardBlock, totalNemo);
    }

    /**
     * @notice Deposit staking token for Nemo rewards
     *
     * @param _pid       Id of the pool to be deposited to
     * @param _amount    Amount of staking tokens to be deposited
     */
    function _deposit(uint256 _pid, uint256 _amount) internal {
        Pool storage pool_ = pool[_pid];
        User storage user_ = user[_pid][msg.sender];

        _updatePool(_pid);

        if (user_.stAmount > 0) {
            (bool success1, uint256 accStake) = user_.stAmount.tryMul(
                pool_.accNemoPerStake
            );
            require(success1, "user stAmount mul accNemoPerStake; overflow");

            (success1, accStake) = accStake.tryDiv(1 ether);
            require(success1, "accStake div 1 ether overflow");

            (bool success2, uint256 pendingNemo_) = accStake.trySub(
                user_.finishedNemo
            );
            require(success2, "accStake sub finishedNemo overflow");

            if (pendingNemo_ > 0) {
                (bool success3, uint256 _pendingNemo) = user_
                    .pendingNemo
                    .tryAdd(pendingNemo_);
                require(success3, "user pendingNemo overflow");
                user_.pendingNemo = _pendingNemo;
            }
        }

        if (_amount > 0) {
            (bool success4, uint256 stAmount) = user_.stAmount.tryAdd(_amount);
            require(success4, "user stAmount overflow");
            user_.stAmount = stAmount;
        }
        (bool success5, uint256 stTokenAmount) = pool_.stTokenAmount.tryAdd(
            _amount
        );
        require(success5, "pool stTokenAmount overflow");
        pool_.stTokenAmount = stTokenAmount;

        (bool success6, uint256 finishedNemo) = user_.stAmount.tryMul(
            pool_.accNemoPerStake
        );
        require(success6, "user stAmount mul accNemoPerStake; overflow");

        (success6, finishedNemo) = finishedNemo.tryDiv(1 ether);
        require(success6, "finishedNemo div 1 ether overflow");

        user_.finishedNemo = finishedNemo;

        emit Deposit(msg.sender, _pid, _amount);
    }

    /**
     * @notice Safe Nemo transfer function, just in case if rounding error causes pool to not have enough Nemos
     *
     * @param _to        Address to get transferred Nemos
     * @param _amount    Amount of Nemo to be transferred
     */
    function _safeNemoTransfer(address _to, uint256 _amount) internal {
        uint256 nemoBal = nemo.balanceOf(address(this));

        if (_amount > nemoBal) {
            nemo.safeTransfer(_to, nemoBal);
        } else {
            nemo.safeTransfer(_to, _amount);
        }
    }

    /**
     * @notice Safe ETH transfer function
     *
     * @param _to        Address to get transferred ETH
     * @param _amount    Amount of ETH to be transferred
     */
    function _safeEthTransfer(address _to, uint256 _amount) internal {
        (bool success, bytes memory data) = address(_to).call{value: _amount}(
            ""
        );
        require(success, "ETH transfer call failed");

        if (data.length > 0) {
            require(
                abi.decode(data, (bool)),
                "ETH transfer operation did not succeed"
            );
        }
    }
}
