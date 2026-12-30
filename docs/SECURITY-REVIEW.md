# Security Review — BendDAO V2

Automated security review of the PoC contracts in `src/`. Findings are grouped by severity and include file/line references, impact, evidence, and suggested fixes.

## Summary

| # | Severity | File | Lines | Vulnerability | Confidence |
|---|----------|------|-------|---------------|------------|
| 1 | HIGH | src/libraries/logic/IsolateLogic.sol | 464-472 | Invalid coverage require blocks isolate liquidation whenever a bid is below accrued debt | 9/10 |
| 2 | HIGH | src/libraries/logic/IsolateLogic.sol | 477-483 | Over-decrements bid escrow by `totalExtraAmount`, inflating `availableLiquidity` | 8/10 |
| 3 | HIGH | src/yield/YieldStakingBase.sol, src/yield/wusd/YieldWUSDStaking.sol | 461-468, 493-495 | Unstake fine below residual yield leaves remainder unzeroed; remainder paid twice and underfunds `totalUnstakeFine` | 9/10 |
| 4 | HIGH | src/libraries/logic/IsolateLogic.sol, src/libraries/logic/ValidateLogic.sol | 339, 346-353, 368 / 577-604 | `isolateRedeem` does not verify caller owns the NFT; corrupts accounting and lets third parties cancel auctions | 8/10 |
| 5 | MEDIUM | src/libraries/logic/LiquidationLogic.sol | 304-352 | Cross-liquidation repays debt across all groups instead of the seized collateral's class group | 7/10 |

---

## Findings

### 1. Invalid coverage check blocks isolate liquidation when bid < accrued debt (HIGH)

**Location:** `src/libraries/logic/IsolateLogic.sol:464-472`

For each loan, `totalExtraAmount = Σ max(borrow_i - bid_i, 0)` and `totalRemainAmount = Σ max(bid_i - borrow_i, 0)`. Therefore `totalBorrowAmount + totalRemainAmount = Σ max(bid_i, borrow_i)`, while `totalBidAmount = Σ bid_i`. The second `require` — `(totalBorrowAmount + totalRemainAmount) <= totalBidAmount` — can only hold when `bid_i >= borrow_i` for every loan. If any loan has `bidAmount < borrowAmount`, the check reverts, permanently locking the NFT and escrowed bid.

Since bids are only required to cover debt at bid time while debt accrues interest during the auction window (up to `auctionDuration`), `bidAmount < borrowAmount` is reachable in normal operation.

**Suggested fix:** Remove the second `require` at lines 469-472. The coverage invariant is already enforced by the first check at 464-467.

---

### 2. Bid escrow over-decremented by `totalExtraAmount` (HIGH)

**Location:** `src/libraries/logic/IsolateLogic.sol:477-483`, `src/libraries/logic/VaultLogic.sol:496-501`

When the liquidator pays `totalExtraAmount` (bid below debt), the amount is transferred into liquidity at line 479, then `erc20TransferOutBidAmountToLiqudity(debtAssetData, vars.totalBorrowAmount)` transfers the full debt from bid escrow. It should transfer only `totalBorrowAmount - totalExtraAmount`, because `totalExtraAmount` was just supplied by the liquidator. Otherwise `totalBidAmout` is over-decremented (consuming other auctions' escrow or underflowing) and `availableLiquidity` is inflated.

**Suggested fix:** Change line 483 to `erc20TransferOutBidAmountToLiqudity(debtAssetData, vars.totalBorrowAmount - vars.totalExtraAmount)`.

---

### 3. Unstake fine below residual yield leaves remainder unzeroed (HIGH)

**Location:** `src/yield/YieldStakingBase.sol:461-468, 493-495`; `src/yield/wusd/YieldWUSDStaking.sol:461-467, 492-494`

In the branch where `sd.remainYieldAmount >= vars.nftDebt`, `vars.remainAmount = sd.remainYieldAmount - vars.nftDebt`. If `vars.remainAmount < sd.unstakeFine`, the code adds `sd.unstakeFine - vars.remainAmount` to `extraAmount` but never zeroes `vars.remainAmount`. That remainder is then stored in `sd.remainYieldAmount` and paid to the owner at lines 493-495, so the contract collects only `fine - remainAmount` while `totalUnstakeFine` was incremented by the full fine. `collectFeeToTreasury` will eventually revert because the balance never catches up.

**Suggested fix:** Set `vars.remainAmount = 0;` inside the `else` branch in both contracts.

---

### 4. `isolateRedeem` lacks NFT ownership check (HIGH)

**Location:** `src/libraries/logic/IsolateLogic.sol:339, 346-353, 368`; `src/libraries/logic/ValidateLogic.sol:577-604`

Unlike borrow/repay, `validateIsolateRedeemBasic`/`validateIsolateRedeemLoan` only check `loanStatus == AUCTION` and the reserve asset. `executeIsolateRedeem` then decrements `params.msgSender`'s isolate borrow accounting, charges the bid fine to `msgSender`, pulls the redeem amount from `msgSender`, but decrements `loanData.scaledAmount` of another borrower's loan. Any account with an isolate borrow of at least `redeemThreshold * victimBorrow` in the same `(asset, group)` can force-cancel a victim's auction and corrupt both accounts' accounting (caller underflow on later repay/liquidate; victim phantom borrow).

**Suggested fix:** Require `tokenData.owner == params.msgSender` in `validateIsolateRedeemBasic`/`validateIsolateRedeemLoan`.

---

### 5. Cross-liquidation ignores collateral class group (MEDIUM)

**Location:** `src/libraries/logic/LiquidationLogic.sol:304-352`

`_repayUserERC20Debt` iterates all groups of the debt asset sorted by borrow rate regardless of the seized collateral's `classGroup`. A liquidator can seize healthy-group collateral while the repaid debt is taken from a different (underwater) group, reducing a healthy group's collateral below its own debt and pushing its health factor below 1. This undermines the per-group health-factor isolation added at `ValidateLogic.sol:367-382`.

**Suggested fix:** Restrict liquidation repayment to the debt group(s) matching the seized collateral's `classGroup`, or re-validate each group's health factor after liquidation.

---

## Remediation Status

| # | Status | Fix | Regression Tests |
|---|--------|-----|------------------|
| 1 | Fixed | Removed the invalid coverage `require` in `IsolateLogic.executeIsolateLiquidate` | `TestIntIsolateLiquidate.test_Should_LiquidateWhenBidLessThanAccruedDebt` |
| 2 | Fixed | Transfer only `totalBorrowAmount - totalExtraAmount` from bid escrow to liquidity | `TestIntIsolateLiquidate.test_Should_LiquidateWhenBidLessThanAccruedDebt` |
| 3 | Fixed | Zero `vars.remainAmount` when the unstake fine exceeds remaining yield in both staking contracts | `TestYieldSavingsUSDS.test_Should_collectFeeToTreasuryWhenFineExceedsRemain`, `TestYieldWUSDStaking.test_Should_collectFeeToTreasuryWhenFineExceedsRemain` |
| 4 | Fixed | Require `tokenData.owner == inputParams.msgSender` in `validateIsolateRedeemBasic` | `TestIntIsolateRedeem.test_RevertIf_RedeemByNonOwner` |
| 5 | Fixed | Scope cross liquidation eligibility, debt calculation and repayment to the collateral's `classGroup` | `TestIntCrossLiquidateERC20.test_RevertIf_LiquidateHealthyGroupCollateral`, `TestIntCrossLiquidateERC20.test_Should_LiquidateOnlyCollateralClassGroupDebt`, `TestIntCrossLiquidateERC721.test_Should_LiquidateOnlyCollateralClassGroupDebt` |
