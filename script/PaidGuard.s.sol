// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/PaidToken.sol";
import "../src/PaidAdminTrap.sol";
import "../src/PaidResponse.sol";

contract PaidGuardScript is Script {
    function run() external {
        // Retrieve the private key from the environment variables safely
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        
        // Deriving the deployer's address from the private key
        address deployerAddress = vm.addr(deployerPrivateKey);

        // Define initial parameters for the deployment configuration
        // In a live scenario, change these if you want designated separate roles
        address expectedOwner = deployerAddress;
        address initialMinter = deployerAddress;
        address droseraOperator = deployerAddress;

        // Instruct Foundry to start signing transactions with this key
        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy the core target contract (PaidToken)
        PaidToken token = new PaidToken(initialMinter);
        console.log("PaidToken deployed at:", address(token));

        // 2. Deploy the Drosera Detection Trap contract
        PaidAdminTrap trap = new PaidAdminTrap(
            address(token), 
            expectedOwner, 
            initialMinter
        );
        console.log("PaidAdminTrap deployed at:", address(trap));

        // 3. Deploy the Incident Response Mitigation engine
        PaidResponse responder = new PaidResponse(
            address(token), 
            droseraOperator
        );
        console.log("PaidResponse deployed at:", address(responder));

        // 4. Authorize the Response contract within the Token to allow emergency actions
        token.setResponseContract(address(responder));
        console.log("Security links established successfully.");

        // Stop signing transactions
        vm.stopBroadcast();
    }
}
