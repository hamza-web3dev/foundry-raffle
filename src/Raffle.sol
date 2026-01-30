// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {
    VRFConsumerBaseV2Plus
} from "@chainlink/contracts@1.5.0/src/v0.8/vrf/dev/VRFConsumerBaseV2Plus.sol";
import {
    VRFV2PlusClient
} from "@chainlink/contracts@1.5.0/src/v0.8/vrf/dev/libraries/VRFV2PlusClient.sol";

/**
 * @title Raffle
 * @author MANTRACH Hamza
 * @notice This contract is a simple raffle contract that allows users to enter a raffle and win a prize.
 * @dev This contract is a work in progress and is not intended for production use.
 */
contract Raffle is VRFConsumerBaseV2Plus {
    /**
     * @dev Types
     */
    enum RaffleState {
        OPEN,
        CALCULATING
    }

    /**
     * @dev Attributes
     */
    uint256 private immutable I_ENTRANCE_FEE;
    uint256 private immutable I_INTERVAL;
    bytes32 private immutable KEYHASH;
    uint256 private immutable SUBSCRIPTION_ID;
    uint32 private immutable CALLBACK_GAS_LIMIT;
    uint16 private constant REQUEST_CONFIRMATIONS = 3;
    uint32 private constant NUM_WORDS = 1;
    uint256 private sLastTimeStamp;
    address payable[] private sPlayers;
    address private sRecentWinner;
    RaffleState private sRaffleState;

    /**
     * @dev Events
     */

    event RaffleEntered(address indexed player);
    event WinnerPicked(address indexed winner);
    event RequestedRaffleWinner(uint256 indexed requestId);
    /**
     * @dev Errors
     */
    error Raffle__SendMoreEthToEnterRaffle();
    error Raffle__NotEnoughTimeHasPassed();
    error Raffle__TransferFailed();
    error Raffle__RaffleNotOpen();
    error Raffle__UpKeepNotNeeded(uint256 balance, uint256 players, uint256 state);

    /**
     * @dev Constructor
     */

    constructor(
        uint256 entranceFee,
        uint256 interval,
        address _vrfCoordinator,
        bytes32 _keyhash,
        uint256 subscriptionId,
        uint32 callbackGasLimit
    ) VRFConsumerBaseV2Plus(_vrfCoordinator) {
        I_ENTRANCE_FEE = entranceFee;
        I_INTERVAL = interval;
        KEYHASH = _keyhash;
        SUBSCRIPTION_ID = subscriptionId;
        CALLBACK_GAS_LIMIT = callbackGasLimit;
        sLastTimeStamp = block.timestamp;
        sRaffleState = RaffleState.OPEN;
    }

    function enterRaffle() external payable {
        // require(msg.value >= i_entranceFee, "Insufficient ETH");
        if (sRaffleState != RaffleState.OPEN) {
            revert Raffle__RaffleNotOpen();
        }
        if (msg.value < I_ENTRANCE_FEE) {
            revert Raffle__SendMoreEthToEnterRaffle();
        }
        sPlayers.push(payable(msg.sender));
        emit RaffleEntered(msg.sender);
    }


    function checkUpkeep(bytes memory /* checkData */)
        public
        view
        returns (bool upkeepNeeded, bytes memory /* performData */)
    {
        bool isOpen = (sRaffleState == RaffleState.OPEN);
        bool timePassed = ((block.timestamp - sLastTimeStamp) >= I_INTERVAL);
        bool hasPlayers = (sPlayers.length > 0);
        bool hasBalance = (address(this).balance > 0);
        upkeepNeeded = (isOpen && timePassed && hasPlayers && hasBalance);

        return (upkeepNeeded, "0x0");
    }

    function performUpkeep(bytes calldata /* performData */) external {
        (bool upkeepNeeded, ) = checkUpkeep("");
        if (!upkeepNeeded) {
            revert Raffle__UpKeepNotNeeded(address(this).balance, sPlayers.length, uint256(sRaffleState));
        }

        //getting the random number
        sRaffleState = RaffleState.CALCULATING;
        
        VRFV2PlusClient.RandomWordsRequest memory request = VRFV2PlusClient
            .RandomWordsRequest({
                keyHash: KEYHASH,
                subId: SUBSCRIPTION_ID,
                requestConfirmations: REQUEST_CONFIRMATIONS,
                callbackGasLimit: CALLBACK_GAS_LIMIT,
                numWords: NUM_WORDS,
                extraArgs: VRFV2PlusClient._argsToBytes(
                    VRFV2PlusClient.ExtraArgsV1({
                        nativePayment: false //in fact, true for payment with native tokens, false for LINK.
                    })
                )
            });
        uint256 RequestId = s_vrfCoordinator.requestRandomWords(request);
        emit RequestedRaffleWinner(RequestId);
    }

    function fulfillRandomWords(
        uint256 /* requestId */,
        uint256[] calldata randomWords
    ) internal override {
        uint256 indexOfWinner = randomWords[0] % sPlayers.length;
        address payable recentWinner = sPlayers[indexOfWinner];
        sRecentWinner = recentWinner;
        (bool success, ) = recentWinner.call{value: address(this).balance}("");
        if (!success) {
            revert Raffle__TransferFailed();
        }
        emit WinnerPicked(sRecentWinner);
        //reset the state of the raffle
        sPlayers = new address payable[](0);
        sRaffleState = RaffleState.OPEN;
        sLastTimeStamp = block.timestamp;
    }

    function getEntranceFee() external view returns (uint256) {
        return I_ENTRANCE_FEE;
    }

    function getRaffleState() external view returns (RaffleState) {
        return sRaffleState;
    }

    function getPlayer(uint256 index) external view returns (address) {
        return sPlayers[index];
    }

    function getRecentWinner() external view returns (address) {
        return sRecentWinner;
    }

    function getNumberOfPlayers() external view returns (uint256) {
        return sPlayers.length;
    }


}
