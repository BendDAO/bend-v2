// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.0;

import 'src/libraries/helpers/Constants.sol';
import 'src/libraries/helpers/Errors.sol';

import 'test/helpers/TestUser.sol';
import 'test/setup/TestWithCrossAction.sol';

contract TestIntCrossLiquidateERC20 is TestWithCrossAction {
  function onSetUp() public virtual override {
    super.onSetUp();

    initCommonPools();
  }

  function prepareUSDT(TestUser user) internal override {
    uint256 depositAmount = 100_000 * (10 ** tsUSDT.decimals());
    prepareERC20(user, address(tsUSDT), depositAmount);
  }

  function prepareWETH(TestUser user) internal override {
    uint256 depositAmount = 10 ether;
    prepareERC20(user, address(tsWETH), depositAmount);
  }

  function test_Should_LiquidateUSDT_HasWETH() public {
    prepareUSDT(tsDepositor1);

    prepareWETH(tsBorrower1);

    TestUserAccountData memory accountDataBeforeBorrow = getUserAccountData(address(tsBorrower1), tsCommonPoolId);

    // borrow some eth
    uint8[] memory borrowGroups = new uint8[](1);
    borrowGroups[0] = tsLowRateGroupId;

    uint256[] memory borrowAmounts = new uint256[](1);
    uint256 usdtCurPrice = tsPriceOracle.getAssetPrice(address(tsUSDT));
    borrowAmounts[0] = (accountDataBeforeBorrow.availableBorrowInBase * (10 ** tsUSDT.decimals())) / usdtCurPrice;

    actionCrossBorrowERC20(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsUSDT),
      borrowGroups,
      borrowAmounts,
      new bytes(0)
    );

    // make some interest
    advanceTimes(365 days);

    // drop down eth price to lower heath factor
    uint256 wethCurPrice = tsPriceOracle.getAssetPrice(address(tsWETH));
    uint256 wethNewPrice = (wethCurPrice * 80) / 100;
    tsCLAggregatorWETH.updateAnswer(int256(wethNewPrice));

    TestUserAccountData memory accountDataAfterBorrow = getUserAccountData(address(tsBorrower1), tsCommonPoolId);
    assertLt(accountDataAfterBorrow.healthFactor, 1e18, 'ACC:healthFactor');

    (uint256 actualCollateralToLiquidate, uint256 actualDebtToLiquidate) = tsPoolLens.getUserCrossLiquidateData(
      tsCommonPoolId,
      address(tsBorrower1),
      address(tsWETH),
      0,
      address(tsUSDT),
      borrowAmounts[0]
    );
    assertGt(actualDebtToLiquidate, 0, 'actualDebtToLiquidate');
    assertGt(actualCollateralToLiquidate, 0, 'actualCollateralToLiquidate');

    // liquidate some eth
    tsLiquidator1.approveERC20(address(tsUSDT), type(uint256).max);

    actionCrossLiquidateERC20(
      address(tsLiquidator1),
      tsCommonPoolId,
      address(tsBorrower1),
      address(tsWETH),
      address(tsUSDT),
      borrowAmounts[0],
      false,
      new bytes(0)
    );
  }

  function test_Should_LiquidateUSDT_HasWETH_SupplyAsCollateral() public {
    prepareUSDT(tsDepositor1);

    prepareWETH(tsBorrower1);

    TestUserAccountData memory accountDataBeforeBorrow = getUserAccountData(address(tsBorrower1), tsCommonPoolId);

    // borrow some eth
    uint8[] memory borrowGroups = new uint8[](1);
    borrowGroups[0] = tsLowRateGroupId;

    uint256[] memory borrowAmounts = new uint256[](1);
    uint256 usdtCurPrice = tsPriceOracle.getAssetPrice(address(tsUSDT));
    borrowAmounts[0] = (accountDataBeforeBorrow.availableBorrowInBase * (10 ** tsUSDT.decimals())) / usdtCurPrice;

    actionCrossBorrowERC20(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsUSDT),
      borrowGroups,
      borrowAmounts,
      new bytes(0)
    );

    // make some interest
    advanceTimes(365 days);

    // drop down eth price to lower heath factor
    uint256 wethCurPrice = tsPriceOracle.getAssetPrice(address(tsWETH));
    uint256 wethNewPrice = (wethCurPrice * 80) / 100;
    tsCLAggregatorWETH.updateAnswer(int256(wethNewPrice));

    TestUserAccountData memory accountDataAfterBorrow = getUserAccountData(address(tsBorrower1), tsCommonPoolId);
    assertLt(accountDataAfterBorrow.healthFactor, 1e18, 'ACC:healthFactor');

    TestUserAssetData memory borrowerUADBeforeLiq = getUserAssetData(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsWETH),
      Constants.ASSET_TYPE_ERC20
    );

    // liquidate some eth
    tsLiquidator1.approveERC20(address(tsUSDT), type(uint256).max);

    tsHEVM.prank(address(tsLiquidator1));
    tsCrossLiquidation.crossLiquidateERC20(
      tsCommonPoolId,
      address(tsBorrower1),
      address(tsWETH),
      address(tsUSDT),
      borrowAmounts[0],
      true
    );

    TestUserAssetData memory borrowerUADAfterLiq = getUserAssetData(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsWETH),
      Constants.ASSET_TYPE_ERC20
    );

    TestUserAssetData memory liquidatorUADAfterLiq = getUserAssetData(
      address(tsLiquidator1),
      tsCommonPoolId,
      address(tsWETH),
      Constants.ASSET_TYPE_ERC20
    );
    assertEq(
      liquidatorUADAfterLiq.totalCrossSupply,
      (borrowerUADBeforeLiq.totalCrossSupply - borrowerUADAfterLiq.totalCrossSupply),
      'UAD:totalCrossSupply'
    );
  }

  function test_RevertIf_LiquidateHealthyGroupCollateral() public {
    prepareERC20(tsDepositor1, address(tsWETH), 100 ether);
    prepareUSDT(tsDepositor1);

    prepareWETH(tsBorrower1);
    prepareCrossMAYC(tsBorrower1);

    // group 1: WETH collateral with USDT debt
    uint8[] memory groups1 = new uint8[](1);
    groups1[0] = tsLowRateGroupId;
    uint256[] memory amounts1 = new uint256[](1);
    amounts1[0] = 16_000e6;
    tsBorrower1.crossBorrowERC20(
      tsCommonPoolId,
      address(tsUSDT),
      groups1,
      amounts1,
      address(tsBorrower1),
      address(tsBorrower1)
    );

    // group 3: MAYC collateral with WETH debt
    uint8[] memory groups3 = new uint8[](1);
    groups3[0] = tsHighRateGroupId;
    uint256[] memory amounts3 = new uint256[](1);
    amounts3[0] = 8 ether;
    tsBorrower1.crossBorrowERC20(
      tsCommonPoolId,
      address(tsWETH),
      groups3,
      amounts3,
      address(tsBorrower1),
      address(tsBorrower1)
    );

    // make group 3 unhealthy while group 1 stays healthy and global HF < 1
    tsBendNFTOracle.setAssetPrice(address(tsMAYC), 2 ether);

    TestUserAccountData memory accountData = getUserAccountData(address(tsBorrower1), tsCommonPoolId);
    assertLt(accountData.healthFactor, 1e18, 'global healthFactor not lt 1');

    tsLiquidator1.approveERC20(address(tsWETH), type(uint256).max);

    // cannot seize healthy group 1 WETH collateral to repay group 3 WETH debt
    tsHEVM.expectRevert(bytes(Errors.HEALTH_FACTOR_NOT_BELOW_LIQUIDATION_THRESHOLD));
    tsLiquidator1.crossLiquidateERC20(
      tsCommonPoolId,
      address(tsBorrower1),
      address(tsWETH),
      address(tsWETH),
      1 ether,
      false
    );
  }

  function test_Should_LiquidateOnlyCollateralClassGroupDebt() public {
    prepareERC20(tsDepositor1, address(tsWETH), 100 ether);

    prepareWETH(tsBorrower1);
    prepareCrossMAYC(tsBorrower1);

    // same debt asset WETH borrowed in two different groups
    uint8[] memory groups1 = new uint8[](1);
    groups1[0] = tsLowRateGroupId;
    uint256[] memory amounts1 = new uint256[](1);
    amounts1[0] = 8 ether;
    tsBorrower1.crossBorrowERC20(
      tsCommonPoolId,
      address(tsWETH),
      groups1,
      amounts1,
      address(tsBorrower1),
      address(tsBorrower1)
    );

    uint8[] memory groups3 = new uint8[](1);
    groups3[0] = tsHighRateGroupId;
    uint256[] memory amounts3 = new uint256[](1);
    amounts3[0] = 8 ether;
    tsBorrower1.crossBorrowERC20(
      tsCommonPoolId,
      address(tsWETH),
      groups3,
      amounts3,
      address(tsBorrower1),
      address(tsBorrower1)
    );

    advanceTimes(3 * 365 days);
    tsBendNFTOracle.setAssetPrice(address(tsMAYC), 2 ether);

    TestUserAccountData memory accountData = getUserAccountData(address(tsBorrower1), tsCommonPoolId);
    assertLt(accountData.healthFactor, 1e18, 'global healthFactor not lt 1');

    (, uint256 group1DebtBefore, , ) = tsPoolLens.getUserAssetGroupData(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsWETH),
      tsLowRateGroupId
    );
    (, uint256 group3DebtBefore, , ) = tsPoolLens.getUserAssetGroupData(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsWETH),
      tsHighRateGroupId
    );
    assertGt(group1DebtBefore, 0, 'group1 debt not gt 0');
    assertGt(group3DebtBefore, 0, 'group3 debt not gt 0');

    tsLiquidator1.approveERC20(address(tsWETH), type(uint256).max);
    tsLiquidator1.crossLiquidateERC20(
      tsCommonPoolId,
      address(tsBorrower1),
      address(tsWETH),
      address(tsWETH),
      1 ether,
      false
    );

    (, uint256 group1DebtAfter, , ) = tsPoolLens.getUserAssetGroupData(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsWETH),
      tsLowRateGroupId
    );
    (, uint256 group3DebtAfter, , ) = tsPoolLens.getUserAssetGroupData(
      address(tsBorrower1),
      tsCommonPoolId,
      address(tsWETH),
      tsHighRateGroupId
    );

    assertLt(group1DebtAfter, group1DebtBefore, 'group1 debt not decreased');
    assertEq(group3DebtAfter, group3DebtBefore, 'group3 debt changed');
  }
}
