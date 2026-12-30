// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.0;

import 'src/libraries/helpers/Constants.sol';
import 'src/libraries/helpers/Errors.sol';

import 'test/setup/TestWithBaseAction.sol';

contract TestIntWithdrawERC721 is TestWithBaseAction {
  function onSetUp() public virtual override {
    super.onSetUp();

    initCommonPools();
  }

  function test_RevertIf_ListEmpty() public {
    uint256[] memory tokenIds = new uint256[](0);

    actionWithdrawERC721(
      address(tsDepositor1),
      tsCommonPoolId,
      address(tsBAYC),
      tokenIds,
      Constants.SUPPLY_MODE_CROSS,
      bytes(Errors.INVALID_ID_LIST)
    );
  }

  function test_Should_Withdraw_Cross() public {
    uint256[] memory tokenIds = tsDepositor1.getTokenIds();

    tsDepositor1.setApprovalForAllERC721(address(tsBAYC), true);

    actionDepositERC721(
      address(tsDepositor1),
      tsCommonPoolId,
      address(tsBAYC),
      tokenIds,
      Constants.SUPPLY_MODE_CROSS,
      new bytes(0)
    );

    actionWithdrawERC721(
      address(tsDepositor1),
      tsCommonPoolId,
      address(tsBAYC),
      tokenIds,
      Constants.SUPPLY_MODE_CROSS,
      new bytes(0)
    );
  }

  function test_Should_Withdraw_Isolate() public {
    uint256[] memory tokenIds = tsDepositor1.getTokenIds();

    tsDepositor1.setApprovalForAllERC721(address(tsBAYC), true);

    actionDepositERC721(
      address(tsDepositor1),
      tsCommonPoolId,
      address(tsBAYC),
      tokenIds,
      Constants.SUPPLY_MODE_ISOLATE,
      new bytes(0)
    );

    actionWithdrawERC721(
      address(tsDepositor1),
      tsCommonPoolId,
      address(tsBAYC),
      tokenIds,
      Constants.SUPPLY_MODE_ISOLATE,
      new bytes(0)
    );
  }

  function test_RevertIf_WithdrawCrossCollateralWhileGroupHasDebt() public {
    prepareWETH(tsDepositor1);

    tsBorrower1.approveERC20(address(tsWETH), type(uint256).max);
    tsBorrower1.depositERC20(tsCommonPoolId, address(tsWETH), 1 ether, address(tsBorrower1));

    uint256[] memory tokenIds = prepareCrossMAYC(tsBorrower1);

    uint8[] memory borrowGroups = new uint8[](1);
    borrowGroups[0] = tsHighRateGroupId;
    uint256[] memory borrowAmounts = new uint256[](1);
    borrowAmounts[0] = 0.8 ether;

    tsBorrower1.crossBorrowERC20(
      tsCommonPoolId,
      address(tsWETH),
      borrowGroups,
      borrowAmounts,
      address(tsBorrower1),
      address(tsBorrower1)
    );

    actionWithdrawERC721(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsMAYC),
      tokenIds,
      Constants.SUPPLY_MODE_CROSS,
      bytes(Errors.HEALTH_FACTOR_BELOW_LIQUIDATION_THRESHOLD)
    );
  }

  function test_RevertIf_PartialWithdrawMakesGroupHealthFactorBelowOne() public {
    prepareWETH(tsDepositor1);

    tsBorrower1.approveERC20(address(tsWETH), type(uint256).max);
    tsBorrower1.depositERC20(tsCommonPoolId, address(tsWETH), 100 ether, address(tsBorrower1));

    uint256[] memory tokenIds = prepareCrossMAYC(tsBorrower1);

    uint8[] memory borrowGroups = new uint8[](1);
    borrowGroups[0] = tsHighRateGroupId;
    uint256[] memory borrowAmounts = new uint256[](1);
    borrowAmounts[0] = 8.5 ether;

    tsBorrower1.crossBorrowERC20(
      tsCommonPoolId,
      address(tsWETH),
      borrowGroups,
      borrowAmounts,
      address(tsBorrower1),
      address(tsBorrower1)
    );

    uint256[] memory withdrawTokenIds = new uint256[](2);
    withdrawTokenIds[0] = tokenIds[0];
    withdrawTokenIds[1] = tokenIds[1];

    actionWithdrawERC721(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsMAYC),
      withdrawTokenIds,
      Constants.SUPPLY_MODE_CROSS,
      bytes(Errors.HEALTH_FACTOR_BELOW_LIQUIDATION_THRESHOLD)
    );
  }
}
