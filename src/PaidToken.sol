// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract PaidToken {
    string public name = "PAID Network Mock";
    string public symbol = "PAID";
    uint256 public totalSupply;

    address public owner;
    address public minter;
    address public responseContract;
    bool public paused;

    mapping(address => uint256) public balanceOf;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event OwnerChanged(address indexed oldOwner, address indexed newOwner);
    event MinterChanged(address indexed oldMinter, address indexed newMinter);
    event ProtocolPaused();

    modifier onlyOwner() {
        require(msg.sender == owner, "NOT_OWNER");
        _;
    }

    modifier whenNotPaused() {
        require(!paused, "PROTOCOL_PAUSED");
        _;
    }

    constructor(address _minter) {
        owner = msg.sender;
        minter = _minter;
    }

    function setResponseContract(address _responseContract) external onlyOwner {
        responseContract = _responseContract;
    }

    function changeOwner(address _newOwner) external onlyOwner {
        emit OwnerChanged(owner, _newOwner);
        owner = _newOwner;
    }

    function changeMinter(address _newMinter) external onlyOwner {
        emit MinterChanged(minter, _newMinter);
        minter = _newMinter;
    }

    function mint(address _to, uint256 _amount) external whenNotPaused {
        require(msg.sender == minter, "NOT_MINTER");
        totalSupply += _amount;
        balanceOf[_to] += _amount;
        emit Transfer(address(0), _to, _amount);
    }

    // The core mitigation hook
    function emergencyPause() external {
        require(msg.sender == responseContract, "NOT_RESPONSE_CONTRACT");
        paused = true;
        emit ProtocolPaused();
    }
}
