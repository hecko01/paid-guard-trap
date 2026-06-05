// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/PaidToken.sol";
import "../src/PaidAdminTrap.sol";
import "../src/PaidResponse.sol";

contract PaidGuardTest is Test {
    PaidToken public token;
    PaidAdminTrap public trap;
    PaidResponse public responder;

    address public admin = address(0xAD111);
    address public operator = address(0x0999);
    address public initialMinter = address(0x1111);
    address public attacker = address(0xBAD);
    address public randomUser = address(0x4444);

    function setUp() public {
        vm.startPrank(admin);
        
        // Deploy core contracts
        token = new PaidToken(initialMinter);
        trap = new PaidAdminTrap(address(token), admin, initialMinter);
        responder = new PaidResponse(address(token), operator);
        
        // Wire up the token to trust the response engine
        token.setResponseContract(address(responder));
        
        vm.stopPrank();
    }

    // ==========================================
    // NORMAL OPERATIONAL TESTS
    // ==========================================
    
    function test_NormalMintingSucceeds() public {
        vm.prank(initialMinter);
        token.mint(randomUser, 1000);
        assertEq(token.balanceOf(randomUser), 1000);
    }

    function test_StateIsHealthyInitially() public view {
        bytes memory collected = trap.collect();
        bytes[] memory data = new bytes[](1);
        data[0] = collected;

        (bool responseRequired, bytes memory payload) = trap.shouldRespond(data);
        assertFalse(responseRequired);
        assertEq(abi.decode(payload, (bytes32)), bytes32("STATE_HEALTHY"));
    }

    function test_NonMinterCannotMint() public {
        vm.startPrank(randomUser);
        vm.expectRevert("NOT_MINTER");
        token.mint(randomUser, 1000);
        vm.stopPrank();
    }

    function test_ChangeOwnerViaAdminWorks() public {
        vm.prank(admin);
        token.changeOwner(address(0x8888));
        assertEq(token.owner(), address(0x8888));
    }

    // ==========================================
    // EXPLOIT DETECTION TESTS
    // ==========================================

    function test_TrapDetectsOwnerHijack() public view {
        PaidAdminTrap.CollectOutput memory badOutput = PaidAdminTrap.CollectOutput({
            currentOwner: attacker,
            currentMinter: initialMinter,
            expectedOwner: admin,
            expectedMinter: initialMinter
        });

        bytes[] memory data = new bytes[](1);
        data[0] = abi.encode(badOutput);

        (bool responseRequired, ) = trap.shouldRespond(data);
        assertTrue(responseRequired, "Trap failed to detect owner hijack!");
    }

    function test_TrapDetectsMinterHijack() public view {
        PaidAdminTrap.CollectOutput memory badOutput = PaidAdminTrap.CollectOutput({
            currentOwner: admin,
            currentMinter: attacker,
            expectedOwner: admin,
            expectedMinter: initialMinter
        });

        bytes[] memory data = new bytes[](1);
        data[0] = abi.encode(badOutput);

        (bool responseRequired, ) = trap.shouldRespond(data);
        assertTrue(responseRequired, "Trap failed to detect minter hijack!");
    }

    function test_MitigationActivelyPausesToken() public {
        PaidAdminTrap.CollectOutput memory badOutput = PaidAdminTrap.CollectOutput({
            currentOwner: attacker,
            currentMinter: initialMinter,
            expectedOwner: admin,
            expectedMinter: initialMinter
        });

        bytes[] memory data = new bytes[](1);
        data[0] = abi.encode(badOutput);
        (, bytes memory responsePayload) = trap.shouldRespond(data);

        vm.prank(operator);
        responder.executeMitigation(responsePayload);

        assertTrue(token.paused(), "Token contract was not successfully paused!");
    }

    function test_AttackerCannotMintAfterMitigation() public {
        PaidAdminTrap.CollectOutput memory badOutput = PaidAdminTrap.CollectOutput({
            currentOwner: admin,
            currentMinter: attacker,
            expectedOwner: admin,
            expectedMinter: initialMinter
        });

        bytes[] memory data = new bytes[](1);
        data[0] = abi.encode(badOutput);
        (, bytes memory responsePayload) = trap.shouldRespond(data);

        vm.prank(operator);
        responder.executeMitigation(responsePayload);

        vm.startPrank(initialMinter);
        vm.expectRevert("PROTOCOL_PAUSED");
        token.mint(attacker, 1000000);
        vm.stopPrank();
    }

    // ==========================================
    // MALFORMED / FUZZ INPUT PAYLOAD TESTS
    // ==========================================

    function test_TrapRejectsEmptyDataArray() public view {
        bytes[] memory data = new bytes[](0);
        (bool responseRequired, bytes memory payload) = trap.shouldRespond(data);
        assertFalse(responseRequired);
        assertEq(abi.decode(payload, (bytes32)), bytes32("INVALID_DATA_ARRAY_LENGTH"));
    }

    function test_TrapRejectsOverpopulatedDataArray() public view {
        bytes[] memory data = new bytes[](2);
        data[0] = "abc";
        data[1] = "def";
        (bool responseRequired, bytes memory payload) = trap.shouldRespond(data);
        assertFalse(responseRequired);
        assertEq(abi.decode(payload, (bytes32)), bytes32("INVALID_DATA_ARRAY_LENGTH"));
    }

    function test_TrapRejectsTruncatedCollectBytes() public view {
        bytes[] memory data = new bytes[](1);
        data[0] = abi.encodePacked(address(0x1)); 
        (bool responseRequired, bytes memory payload) = trap.shouldRespond(data);
        assertFalse(responseRequired);
        assertEq(abi.decode(payload, (bytes32)), bytes32("MALFORMED_COLLECT_DATA"));
    }

    function test_ResponderRejectsMalformedPayloadSize() public {
        bytes memory badPayload = abi.encodePacked("SHORT");
        vm.prank(operator);
        vm.expectRevert("INVALID_RESPONSE_PAYLOAD_SIZE");
        responder.executeMitigation(badPayload);
    }

    // ==========================================
    // AUTHORIZATION & GOVERNANCE TESTS
    // ==========================================

    function test_NonOperatorCannotExecuteMitigation() public {
        bytes memory mockPayload = abi.encode(bytes32("REASON"), address(0x1));
        vm.prank(randomUser);
        vm.expectRevert("NOT_DROSERA_OPERATOR");
        responder.executeMitigation(mockPayload);
    }

    function test_AdminCanRotateOperator() public {
        vm.prank(admin);
        responder.setOperator(randomUser);
        assertEq(responder.droseraOperator(), randomUser);
    }

    function test_NonAdminCannotRotateOperator() public {
        vm.prank(randomUser);
        vm.expectRevert("NOT_ADMIN");
        responder.setOperator(randomUser);
    }

    function test_EmergencyPauseRestrictedToResponseContract() public {
        vm.prank(randomUser);
        vm.expectRevert("NOT_RESPONSE_CONTRACT");
        token.emergencyPause();
    }

    // ==========================================
    // IDEMPOTENCY / COOLDOWN TESTS
    // ==========================================

    function test_MitigationIsIdempotentAndCannotBeReplayed() public {
        PaidAdminTrap.CollectOutput memory badOutput = PaidAdminTrap.CollectOutput({
            currentOwner: attacker,
            currentMinter: initialMinter,
            expectedOwner: admin,
            expectedMinter: initialMinter
        });

        bytes[] memory data = new bytes[](1);
        data[0] = abi.encode(badOutput);
        (, bytes memory responsePayload) = trap.shouldRespond(data);

        vm.startPrank(operator);
        responder.executeMitigation(responsePayload);

        vm.expectRevert("MITIGATION_ALREADY_SETTLED");
        responder.executeMitigation(responsePayload);
        vm.stopPrank();
    }

    function test_TimestampIsRecordedOnExecution() public {
        PaidAdminTrap.CollectOutput memory badOutput = PaidAdminTrap.CollectOutput({
            currentOwner: attacker,
            currentMinter: initialMinter,
            expectedOwner: admin,
            expectedMinter: initialMinter
        });

        bytes[] memory data = new bytes[](1);
        data[0] = abi.encode(badOutput);
        (, bytes memory responsePayload) = trap.shouldRespond(data);

        uint256 testTime = 1715000000;
        vm.warp(testTime);

        vm.prank(operator);
        responder.executeMitigation(responsePayload);

        assertEq(responder.lastExecutionTimestamp(), testTime);
    }
}
