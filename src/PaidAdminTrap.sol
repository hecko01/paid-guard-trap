// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IDroseraTrap {
    function collect() external view returns (bytes memory);
    function shouldRespond(bytes[] calldata data) external pure returns (bool, bytes memory);
}

contract PaidAdminTrap is IDroseraTrap {
    address public immutable TARGET_TOKEN;
    address public immutable EXPECTED_OWNER;
    address public immutable EXPECTED_MINTER;

    // Upgraded Payload Structure to keep shouldRespond completely pure
    struct CollectOutput {
        address currentOwner;
        address currentMinter;
        address expectedOwner;
        address expectedMinter;
    }

    // Upgraded: Changed criticalReason to bytes32 for fixed 64-byte payload sizing
    struct ResponsePayload {
        bytes32 criticalReason;
        address compromisedAddress;
    }

    constructor(address _targetToken, address _expectedOwner, address _expectedMinter) {
        TARGET_TOKEN = _targetToken;
        EXPECTED_OWNER = _expectedOwner;
        EXPECTED_MINTER = _expectedMinter;
    }

    function collect() external view override returns (bytes memory) {
        (bool successOwner, bytes memory resOwner) = TARGET_TOKEN.staticcall(
            abi.encodeWithSignature("owner()")
        );
        (bool successMinter, bytes memory resMinter) = TARGET_TOKEN.staticcall(
            abi.encodeWithSignature("minter()")
        );

        if (!successOwner || !successMinter) {
            return abi.encode(CollectOutput(address(0), address(0), EXPECTED_OWNER, EXPECTED_MINTER));
        }

        address currentOwner = abi.decode(resOwner, (address));
        address currentMinter = abi.decode(resMinter, (address));

        return abi.encode(CollectOutput(currentOwner, currentMinter, EXPECTED_OWNER, EXPECTED_MINTER));
    }

    function shouldRespond(bytes[] calldata data) external pure override returns (bool, bytes memory) {
        if (data.length != 1) {
            return (false, abi.encode(bytes32("INVALID_DATA_ARRAY_LENGTH")));
        }

        bytes memory rawCollect = data[0];
        if (rawCollect.length != 128) { 
            return (false, abi.encode(bytes32("MALFORMED_COLLECT_DATA")));
        }

        CollectOutput memory output = abi.decode(rawCollect, (CollectOutput));

        if (output.currentOwner != output.expectedOwner) {
            return (true, abi.encode(ResponsePayload("CRITICAL_OWNER_HIJACKED", output.currentOwner)));
        }

        if (output.currentMinter != output.expectedMinter) {
            return (true, abi.encode(ResponsePayload("CRITICAL_MINTER_HIJACKED", output.currentMinter)));
        }

        return (false, abi.encode(bytes32("STATE_HEALTHY")));
    }
}
