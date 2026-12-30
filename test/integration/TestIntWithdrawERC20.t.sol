// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.0;

import 'src/libraries/helpers/Constants.sol';
import 'src/libraries/helpers/Errors.sol';

import 'test/setup/TestWithBaseAction.sol';

contract TestIntWithdrawERC20 is TestWithBaseAction {
  function onSetUp() public virtual override {
    super.onSetUp();

    initCommonPools();
  }

  function test_RevertIf_AmountZero() public {
    uint256 amount = 0 ether;

    actionWithdrawERC20(address(tsDepositor1), tsCommonPoolId, address(tsWETH), amount, bytes(Errors.INVALID_AMOUNT));
  }

  function test_Should_Withdraw_WETH() public {
    uint256 amount = 100 ether;

    tsDepositor1.approveERC20(address(tsWETH), amount);
    actionDepositERC20(address(tsDepositor1), tsCommonPoolId, address(tsWETH), amount, new bytes(0));

    actionWithdrawERC20(address(tsDepositor1), tsCommonPoolId, address(tsWETH), amount, new bytes(0));
  }

  function test_RevertIf_WithdrawERC20LeavesGroupHealthFactorBelowOne() public {
    prepareWETH(tsDepositor1);

    tsBorrower1.approveERC20(address(tsWETH), type(uint256).max);
    tsBorrower1.depositERC20(tsCommonPoolId, address(tsWETH), 100 ether, address(tsBorrower1));
    prepareCrossMAYC(tsBorrower1);

    uint8[] memory borrowGroups = new uint8[](1);
    borrowGroups[0] = tsLowRateGroupId;
    uint256[] memory borrowAmounts = new uint256[](1);
    borrowAmounts[0] = 80 ether;

    tsBorrower1.crossBorrowERC20(
      tsCommonPoolId,
      address(tsWETH),
      borrowGroups,
      borrowAmounts,
      address(tsBorrower1),
      address(tsBorrower1)
    );

    actionWithdrawERC20(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsWETH),
      10 ether,
      bytes(Errors.HEALTH_FACTOR_BELOW_LIQUIDATION_THRESHOLD)
    );
  }
}
