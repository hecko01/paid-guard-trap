// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface ITargetToken {
    function emergencyPause() external;
}

contract PaidResponse {
    address public admin;
    address public droseraOperator;
    address public immutable TARGET_TOKEN;
    
    bool public mitigationExecuted;
    uint256 public lastExecutionTimestamp;

    // Upgraded: Changed criticalReason to bytes32 to match the Trap's payload signature
    struct ResponsePayload {
        bytes32 criticalReason;
        address compromisedAddress;
    }

    event MitigationFired(bytes32 reason, address compromised);
    event OperatorUpdated(address indexed oldOp, address indexed newOp);

    modifier onlyOperator() {
        require(msg.sender == droseraOperator, "NOT_DROSERA_OPERATOR");
        _;
    }

    modifier adminOnly() {
        require(msg.sender == admin, "NOT_ADMIN");
        _;
    }

    constructor(address _targetToken, address _operator) {
        admin = msg.sender;
        droseraOperator = _operator;
        TARGET_TOKEN = _targetToken;
    }

    function setOperator(address _newOperator) external adminOnly {
        emit OperatorUpdated(droseraOperator, _newOperator);
        droseraOperator = _newOperator;
    }

    function executeMitigation(bytes calldata responseData) external onlyOperator {
        require(!mitigationExecuted, "MITIGATION_ALREADY_SETTLED");
        
        // This check will now pass flawlessly since bytes32 + address = exactly 64 bytes
        require(responseData.length == 64, "INVALID_RESPONSE_PAYLOAD_SIZE");
        ResponsePayload memory payload = abi.decode(responseData, (ResponsePayload));

        mitigationExecuted = true;
        lastExecutionTimestamp = block.timestamp;

        ITargetToken(TARGET_TOKEN).emergencyPause();

        emit MitigationFired(payload.criticalReason, payload.compromisedAddress);
    }
}
