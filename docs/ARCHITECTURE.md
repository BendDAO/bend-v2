# BendDAO V2 Architecture Overview

This document describes the overall architecture of BendDAO V2 based on the contracts in `src/`. It is intended for engineers, auditors, and integrators who need a map of the protocol's modules, storage model, accounting mechanisms, risk controls, and extension points.

## 1. System at a Glance

BendDAO V2 is a multi-pool, over-collateralized lending protocol supporting:

- **ERC20 lending**: supply ERC20 assets to earn interest and borrow against eligible collateral.
- **ERC721 lending**: use NFTs as collateral in either cross-margin or isolate mode.
- **Cross lending**: a single account aggregates collateral and debt across enabled lending groups, while each collateral class group backs debt in the corresponding group.
- **Isolate lending**: each NFT has an independent loan, auction, and liquidation lifecycle.
- **Yield leverage**: whitelisted yield managers/staking contracts can borrow liquidity against NFTs and deploy it into external yield protocols.
- **Flash loans**: ERC20 and ERC721 flash loans.
- **Upgradeable modular design**: all business logic is split into modules that execute against a single `PoolManager` storage hub.

### High-Level Component Diagram

```mermaid
flowchart TB
    U[Users / Integrators] --> PM[PoolManager<br/>storage hub + dispatcher]

    subgraph Modules[External Modules]
        BV[BVault]
        CL[CrossLending]
        CLQ[CrossLiquidation]
        IL[IsolateLending]
        ILQ[IsolateLiquidation]
        FL[FlashLoan]
        YD[Yield]
        CFG[Configurator]
        CFGP[ConfiguratorPool]
        LENS[PoolLens / UIPoolLens]
        INST[Installer]
    end

    PM -->|dispatch delegatecall| Modules

    subgraph Core[Core Contracts]
        AP[AddressProvider]
        ACL[ACLManager]
        PO[PriceOracle]
        YR[YieldRegistry]
        IRM[DefaultInterestRateModel]
    end

    AP --> ACL
    AP --> PO
    AP --> YR
    AP --> PM

    PO --> CH[Chainlink Aggregators]
    PO --> BNFT[Bend NFT Oracle]
    PO --> BTOK[Bend Token Oracle]

    subgraph External[External Protocols]
        STAKING[Lido / Ether.fi / sDAI / sUSDS / WUSD Staking]
    end

    YD --> STAKING
    STAKING --> YR
```

## 2. Core Architectural Pattern

### 2.1 PoolManager as the Storage Hub

`PoolManager` (`src/PoolManager.sol`) is the single contract that owns the protocol's persistent storage. It inherits `Base`, which inherits `Storage` and `Pausable`, and stores:

- `reentrancyLock`
- `moduleLookup`: `moduleId => implementation`
- `proxyLookup`: `moduleId => proxy`
- `trustedSenders`: `proxy => TrustedSenderInfo`

Business logic lives in modules under `src/modules/`. A user calls a module's proxy; the proxy forwards the call to `PoolManager.dispatch()`. `PoolManager` validates that the caller is a trusted proxy, then `delegatecall`s the module implementation so that all module logic reads and writes `PoolManager`'s storage.

`BaseModule.unpackTrailingParamMsgSender()` recovers the original caller address appended to calldata during the proxy → dispatcher hop. This preserves the real `msg.sender` semantics inside delegatecalled module logic.

Two module categories exist:

- **Single-proxy modules**: one proxy per module id, created by `Base._createProxy()`.
- **Multi-proxy modules**: additional proxies can share an implementation, selected at dispatch time.

The shared `reentrancyLock` in `Base` is used by the `nonReentrant` modifier across modules, protecting the protocol's storage against cross-module reentrancy.

### 2.2 Module Map

Module IDs are defined in `src/libraries/helpers/Constants.sol`.

| ID | Module | Contract | Main Responsibilities |
|----|--------|----------|-----------------------|
| 1 | Installer | `src/modules/Installer.sol` | Install/upgrade module implementations and create per-module proxies |
| 2 | Configurator | `src/modules/Configurator.sol` | Per-pool asset, risk, group, fee, cap, and yield configuration |
| 3 | BVault | `src/modules/BVault.sol` | Deposit/withdraw ERC20 & ERC721, supply-mode switch, fee collection, authorization, delegation |
| 4 | PoolLens | `src/modules/PoolLens.sol` | Read-only protocol and user queries |
| 5 | FlashLoan | `src/modules/FlashLoan.sol` | ERC20 and ERC721 flash loans |
| 6 | Yield | `src/modules/Yield.sol` | Yield-manager borrowing/repayment and NFT token locking |
| 7 | ConfiguratorPool | `src/modules/ConfiguratorPool.sol` | Pool creation/deletion, pool pause, pool groups, yield enablement, global pause |
| 11 | CrossLending | `src/modules/CrossLending.sol` | Cross borrow/repay ERC20 |
| 12 | CrossLiquidation | `src/modules/CrossLiquidation.sol` | Cross liquidation of ERC20 and ERC721 collateral |
| 21 | IsolateLending | `src/modules/IsolateLending.sol` | Isolate NFT borrow/repay |
| 22 | IsolateLiquidation | `src/modules/IsolateLiquidation.sol` | Isolate auction, redeem, and liquidation |
| 31 | UIPoolLens | `src/modules/UIPoolLens.sol` | UI-oriented account/isolate simulation queries |

### 2.3 Registry and Access Control

#### AddressProvider

`AddressProvider` (`src/AddressProvider.sol`) is the protocol-wide registry. It is `Ownable2StepUpgradeable` and stores addresses by `bytes32` keys:

- `WRAPPED_NATIVE_TOKEN`
- `TREASURY`
- `ACL_ADMIN`
- `ACL_MANAGER`
- `PRICE_ORACLE`
- `POOL_MANAGER`
- `YIELD_REGISTRY`
- `DELEGATE_REGISTRY_V2`

It also exposes module resolution helpers (`getPoolModuleImplementation`, `getPoolModuleProxy`, `getPoolModuleProxies`) so external contracts and scripts can resolve the active module addresses.

#### ACLManager

`ACLManager` (`src/ACLManager.sol`) is an OpenZeppelin `AccessControlUpgradeable` registry with three roles:

- `POOL_ADMIN_ROLE`: protocol and pool configuration, module installation, pause/unpause, yield configuration, fee collection.
- `EMERGENCY_ADMIN_ROLE`: global pause and emergency pool operations.
- `ORACLE_ADMIN_ROLE`: oracle source configuration.

The default admin role is granted to the ACL admin configured in `AddressProvider` during initialization.

### 2.4 Storage Layout and Upgrade Model

- All protocol state is stored in a single namespaced storage struct (`DataTypes.PoolStorage`) accessed via `StorageSlot.getPoolStorage()`.
- The storage slot is a constant derived from `keccak256("benddao.storage.v2.pool")`, avoiding collisions with inherited/proxy storage.
- `Storage` defines the dispatcher/module tables and reserves a storage gap (`uint256[46] private __gap`).
- Modules are stateless with respect to persistent protocol data; they read/write through the namespaced `PoolStorage` accessor.
- Module upgrades are performed by installing a new implementation address via `Installer.installModules()`. The `moduleGitCommit` immutable on each module records the source revision associated with the implementation.
- The project documentation describes storage-layout snapshot checks (`storage-layout.sh`) and foundry-storage-check usage to protect proxied layouts.
- `BendV1Migration` (`src/migrations/BendV1Migration.sol`) supports migrating positions from the BendDAO V1 protocol using flash-loan style callbacks.

## 3. Domain Model

### 3.1 PoolData

Each pool is represented by `DataTypes.PoolData`:

- `poolId`, `name`, `isPaused`
- `groupList` and `enabledGroups`: enabled lending/yield groups
- `assetList` / `assetLookup`: assets registered in the pool
- `loanLookup[nftAsset][tokenId]`: isolate loan state per NFT
- `accountLookup[user]`: user supplied/borrowed asset sets and operator authorizations
- `isYieldEnabled`, `isYieldPaused`, `yieldGroup`

A pool is self-contained: assets, groups, users, and isolate loans are scoped by `poolId`. There is no cross-pool sharing of collateral or debt.

### 3.2 Asset Model

`DataTypes.AssetData` stores configuration, accounting, and interest state for an asset.

**Configuration fields:**

- `underlyingAsset`, `assetType` (`ERC20` or `ERC721`), `underlyingDecimals`
- `classGroup`: the group whose debt this asset collateralizes
- status flags: `isActive`, `isFrozen`, `isPaused`, `isBorrowingEnabled`, `isFlashLoanEnabled`, `isYieldEnabled`, `isYieldPaused`
- risk parameters: `feeFactor`, `collateralFactor`, `liquidationThreshold`, `liquidationBonus`
- isolate auction parameters: `redeemThreshold`, `bidFineFactor`, `minBidFineFactor`, `auctionDuration`
- limits: `supplyCap`, `borrowCap`, `yieldCap`

**Accounting fields:**

- `totalScaledCrossSupply`, `totalScaledIsolateSupply`
- `availableLiquidity`
- `totalBidAmout` (isolate auction escrow)
- `userScaledCrossSupply`, `userScaledIsolateSupply`
- `erc721TokenData[tokenId]` (`owner`, `supplyMode`, `lockerAddr`)
- `groupLookup[groupId]` / `groupList`

### 3.3 Groups and Class Groups

BendDAO V2 separates risk by **group**:

- Lending groups are IDs `1..3` (`GROUP_ID_LEND_MIN`..`GROUP_ID_LEND_MAX`).
- Group `0` is the reserved yield group (`GROUP_ID_YIELD`).
- An asset's `classGroup` identifies which lending group its supplied value contributes to.
- To borrow an asset in group `g`, the account must have collateral in class group `g`, and the group-specific LTV/health checks apply.

Each `DataTypes.GroupData` stores:

- `rateModel`
- `totalScaledCrossBorrow`, `userScaledCrossBorrow`
- `totalScaledIsolateBorrow`, `userScaledIsolateBorrow`
- `borrowRate`, `borrowIndex`, `groupId`

This enables multiple borrow markets for the same asset, each with its own interest rate model, utilization/rate, and index, backed by a distinct collateral class group.

### 3.4 Account Model and Authorization

`DataTypes.AccountData` tracks:

- `suppliedAssets` and `borrowedAssets` sets, used to enumerate user positions when calculating account data.
- `operatorAuthorizations[asset][operator]`, allowing an operator to act on behalf of a user for a specific asset.

Functions accepting an `onBehalf` parameter validate that the caller is either `onBehalf` or an authorized operator (`ValidateLogic.validateSenderApproved`).

### 3.5 Supply Modes

ERC20 assets are supplied in cross-margin form (`totalScaledCrossSupply`). ERC721 assets support two modes:

- **Cross mode (`SUPPLY_MODE_CROSS`)**: NFT collateral contributes to the account's cross-margin collateral in its `classGroup` and can back grouped borrow positions.
- **Isolate mode (`SUPPLY_MODE_ISOLATE`)**: each NFT has an independent `IsolateLoanData` entry; borrowing and liquidation are scoped to that token.

An NFT owner can switch modes via `BVault.setERC721SupplyMode()` when the token is not part of an isolate loan and the post-switch health factor remains valid.

## 4. Accounting and Interest Rate Architecture

### 4.1 Scaled Balances and Indices

The protocol uses ray math (`1e27`) for scaled accounting:

- Supply is tracked with an asset-level `supplyIndex`.
- Borrow is tracked with a group-level `borrowIndex`.
- User balances and total balances are stored as scaled units and converted with `rayMul(index)` / `rayDiv(index)`.

This design avoids per-user interest accrual loops: state is updated lazily through index updates.

### 4.2 Interest Accrual

`InterestLogic` implements index and rate updates.

`updateInterestIndexs(poolData, assetData)` runs at most once per block (`lastUpdateTimestamp == block.timestamp` short-circuit):

1. Updates the asset supply index using linear interest accrued from `supplyRate`.
2. For every enabled group of the asset:
   - updates the group `borrowIndex` using compounded interest from `groupData.borrowRate`;
   - accrues treasury fees (`_accrueFeeToTreasury`) by valuing the debt increase on that group and adding the fee share to `assetData.accruedFee` as scaled supply.

Treasury fees are later materialized as cross-supply claims for the treasury through `BVault.collectFeeToTreasury()`, which increases the treasury's cross-supply balance rather than moving underlying out of the vault.

### 4.3 Interest Rate Model

`InterestLogic.updateInterestRates(...)`:

1. Computes total asset debt as the sum over groups of `(totalScaledCrossBorrow + totalScaledIsolateBorrow) * borrowIndex`.
2. Computes asset-level utilization:
   `utilization = totalAssetDebt / (availableLiquidity + liquidityAdded - liquidityTaken + totalAssetDebt)`.
3. For each group, calls its configured `rateModel.calculateGroupBorrowRate(poolId, asset, asset, groupId, utilization)`.
4. Computes the asset borrow rate as the debt-weighted average of group borrow rates.
5. Computes the supply rate as `borrowRate * utilization * (1 - feeFactor)`.

The default implementation (`src/irm/DefaultInterestRateModel.sol`) is a two-slope model parameterized by:

- optimal utilization rate
- base variable borrow rate
- variable rate slope 1 (up to optimal utilization)
- variable rate slope 2 (above optimal utilization)

### 4.4 Vault Transfer Accounting

`VaultLogic` wraps all liquidity movements and enforces accounting consistency:

- `erc20TransferInLiquidity` / `erc20TransferOutLiquidity` update `availableLiquidity` and verify the actual token balance delta of the pool.
- `erc20TransferInBidAmount`, `erc20TransferOutBidAmount`, and `erc20TransferOutBidAmountToLiqudity` manage isolate auction escrow via `totalBidAmout`, which is kept separate from `availableLiquidity`.
- ERC721 transfers update token ownership/supply counters and enforce token state transitions.
- Native token operations are wrapped/unwrapped through the configured wrapped native token (e.g., WETH) in the calling wallet.

## 5. Risk and Health Factor Model

### 5.1 Cross Account Health

`GenericLogic.calculateUserAccountData(...)` aggregates:

- Total collateral value and total debt value in the oracle base currency.
- Average LTV and average liquidation threshold.
- Per-group arrays:
  - `allGroupsCollateralInBaseCurrency`
  - `allGroupsDebtInBaseCurrency`
  - `allGroupsAvgLtv`
  - `allGroupsAvgLiquidationThreshold`

The global health factor is:

```
HF = (totalCollateralInBaseCurrency * avgLiquidationThreshold) / totalDebtInBaseCurrency
```

A health factor below `1e18` (`HEALTH_FACTOR_LIQUIDATION_THRESHOLD`) means the account is liquidatable.

### 5.2 Group-Scoped Health Checks

`ValidateLogic.validateHealthFactor(...)` enforces:

- Global health factor >= `1`.
- For every lending group with debt, the group health factor >= `1`.

`validateHealthFactor` is called after state-changing risk operations including:

- cross borrow (`BorrowLogic.executeCrossBorrowERC20`),
- ERC20 withdraw (`SupplyLogic.executeWithdrawERC20`),
- cross ERC721 withdraw (`SupplyLogic.executeWithdrawERC721`),
- ERC721 supply-mode switch (`SupplyLogic.executeSetERC721SupplyMode`).

Cross borrow validation also enforces group-scoped LTV: a borrow in group `g` requires collateral in class group `g` and must satisfy that group's LTV constraint.

### 5.3 Liquidation

Cross liquidation (`LiquidationLogic`) is group-scoped:

- The liquidation trigger checks the health factor of the collateral asset's `classGroup`.
- User debt calculations and repayment are restricted to the debt group matching the seized collateral's `classGroup`.
- ERC721 collateral debt coverage is computed from the collateral class group's debt/collateral ratio.
- Close factor is 50% when HF is above `CLOSE_FACTOR_HF_THRESHOLD` (`0.95e18`), and 100% below it.
- Seized collateral includes the configured `liquidationBonus`.
- `supplyAsCollateral` can retain the seized collateral as a cross-supply position for the liquidator instead of transferring it out.

### 5.4 Isolate Liquidation

Isolate loans have their own auction lifecycle (`IsolateLogic`):

1. **Auction**: an unhealthy isolate loan can start an auction. A bid must be at least the current borrow amount and at least the liquidation price. The first bidder records the auction start timestamp; later bids must improve the previous bid by at least 1%.
2. **Redeem**: before auction end, the borrower may redeem the NFT by repaying `redeemThreshold` of the debt plus a bid fine to the first bidder.
3. **Liquidate**: after auction end, the winning bidder receives the NFT. The bid escrow covers part of the debt; if the bid is lower than accrued debt, the liquidator supplies the shortfall (`totalExtraAmount`). Bid surplus above debt is returned to the borrower. Only the escrowed bid amount net of extra input is moved to `availableLiquidity`.

Auction parameters (`redeemThreshold`, `bidFineFactor`, `minBidFineFactor`, `auctionDuration`) are configured per NFT asset.

### 5.5 Caps, Pauses, and Asset Status

- **Global pause**: `ConfiguratorPool.setGlobalPause()` by emergency admin; applied through `Pausable` on user-facing modules.
- **Pool pause**: `poolData.isPaused`, checked by `ValidateLogic.validatePoolBasic`.
- **Asset status**: `isActive`, `isFrozen`, `isPaused`, `isBorrowingEnabled`, `isFlashLoanEnabled`, `isYieldEnabled`, `isYieldPaused`.
- **Caps**: `supplyCap`, `borrowCap`, asset-level `yieldCap`, and per-manager `yieldManagerLookup[manager].yieldCap`.

## 6. Module Responsibilities and Main Flows

### 6.1 BVault (Supply and Withdraw)

`src/modules/BVault.sol` exposes:

- `depositERC20` / `withdrawERC20`
- `depositERC721` / `withdrawERC721`
- `setERC721SupplyMode`
- `collectFeeToTreasury`
- `delegateERC721` (delegation through `DelegateRegistryV2`)
- `setAuthorization` (asset-level operator approval)

ERC20 deposits increase cross supply and transfer liquidity in. Withdrawals decrease supply, transfer liquidity out, and re-check health factor. ERC721 withdrawals validate ownership/mode/locker state; cross withdrawals re-check health factor. Isolate withdrawals require no active isolate loan and no locker.

### 6.2 CrossLending

`CrossLending` provides:

- `crossBorrowERC20(poolId, asset, groups, amounts, onBehalf, receiver)`
- `crossRepayERC20(poolId, asset, groups, amounts, onBehalf)`

Borrowing validates borrower authorization, group LTV, liquidity, caps, updates group borrow balances, updates interest rates, and validates per-group health. Repayment reduces group debt up to outstanding debt, updates rates, and transfers liquidity in.

### 6.3 CrossLiquidation

`CrossLiquidation` provides:

- `crossLiquidateERC20(...)`
- `crossLiquidateERC721(...)`

Both paths:

1. Validate params and update interest indexes.
2. Compute user account data including collateral value.
3. Verify the collateral class group is below the liquidation threshold.
4. Compute the debt to cover (close factor) and collateral to seize (liquidation bonus).
5. Repay debt only in the matching group.
6. Transfer or supply the seized collateral to the liquidator.
7. Clear empty position flags.

### 6.4 IsolateLending and IsolateLiquidation

`IsolateLending` provides `isolateBorrow` and `isolateRepay`. Isolate loan state lives in `poolData.loanLookup[nftAsset][tokenId]` and is tied to the NFT asset's `classGroup`.

`IsolateLiquidation` provides:

- `isolateAuction` (bid into an auction)
- `isolateRedeem` (borrower exits auction)
- `isolateLiquidate` (settle auction after end)

Borrower/owner checks are enforced on isolate actions, including ownership validation on redeem.

### 6.5 FlashLoan

`src/modules/FlashLoan.sol` supports:

- `flashLoanERC20`: validates enabled assets, transfers assets to a receiver, calls `executeOperationERC20`, and requires the receiver to return the same amounts.
- `flashLoanERC721`: validates asset enablement, token ownership, and isolate loan status; transfers NFTs out, calls `executeOperationERC721`, and requires them to be returned.

`flashLoanERC20` intentionally does not use the shared `nonReentrant` modifier (as noted in the module comment); `flashLoanERC721` does.

### 6.6 Yield and Leverage Staking

The yield subsystem has two layers.

**Protocol yield module** (`src/modules/Yield.sol`, `YieldLogic`):

- Whitelisted yield managers can borrow against a pool's yield group (`poolData.yieldGroup`, group `0`) without standard account collateral, subject to asset-level and manager-level yield caps.
- Yield managers can repay yield debt.
- NFT locking (`yieldSetERC721TokenData`) records a `lockerAddr` on an isolate-mode NFT, preventing conflicting withdrawals/transfers.

**Staking managers** (`src/yield/YieldStakingBase.sol`, `YieldWUSDStaking`, and protocol-specific implementations):

- `YieldRegistry` deploys `YieldAccount` clones for each manager/user and authorizes yield managers.
- A `YieldAccount` is controlled by its manager and can execute arbitrary calls/transfers to interact with external staking protocols.
- The staking contract:
  1. Borrows underlying from the pool via `yieldBorrowERC20`.
  2. Deposits into the external protocol (Lido, Ether.fi, sDAI, sUSDS, WUSD staking) through the user's `YieldAccount`.
  3. Tracks debt shares and yield shares per NFT.
  4. Locks the NFT into the staking contract.
  5. Supports user unstake/repay and bot-admin forced unstake when health falls below a configured threshold, applying an unstake fine.
  6. Releases the NFT when debt and fine are settled.
- `collectFeeToTreasury` collects accrued unstake fines.
- Protocol-specific contracts implement `protocolDeposit`, `protocolClaimWithdraw`, `protocolRequestWithdrawal`, and yield conversion hooks.

### 6.7 Configurator and ConfiguratorPool

- `Configurator`: asset registration/removal, asset groups, status flags, collateral/auction/fee parameters, caps, yield enablement/caps/rate models, manager caps.
- `ConfiguratorPool`: global pause, pool creation/deletion/rename/pause, pool group management, pool yield enablement/pause.

All configuration functions validate the caller through `PoolLogic.checkCallerIsPoolAdmin` or `checkCallerIsEmergencyAdmin` where appropriate, and validate the target pool/asset state through `ConfigureLogic`.

### 6.8 Query Layer

- `PoolLens`: pool/asset/user queries, health factor, group data, isolate loan/auction/liquidation data, and cross-liquidation previews.
- `UIPoolLens`: simulation helpers for supply/withdraw/borrow/repay calculations and isolate collateral simulations.

These are read-only modules intended for frontends and integrations; they delegate to `QueryLogic` and `LiquidationLogic.view*` helpers.

### 6.9 Migrations

`BendV1Migration` uses ERC20/ERC721 flash-loan callbacks to migrate V1 deposits/borrows into V2 pools. It is a separate upgradeable contract using `AddressProvider` for both V1 and V2 references.

## 7. Oracle Architecture

`PriceOracle` (`src/PriceOracle.sol`) is the single price entry point used by risk and liquidation logic.

- `BASE_CURRENCY` / `BASE_CURRENCY_UNIT`: protocol base currency (e.g., USD, 8 decimals in configuration).
- `NFT_BASE_CURRENCY` / `NFT_BASE_CURRENCY_UNIT`: NFT oracle base currency (e.g., ETH, 18 decimals).
- Source types per asset (`ORACLE_TYPE_CHAIN_LINK`, `ORACLE_TYPE_BEND_NFT`, `ORACLE_TYPE_BEND_TOKEN`):
  - **Chainlink**: ERC20 prices from configured aggregators, with `answer > 0`, `updatedAt != 0`, and `answeredInRound >= roundId` staleness/integrity checks.
  - **Bend NFT Oracle**: NFT prices stored in NFT base currency; if NFT base currency differs from protocol base currency, converted through the Chainlink base-currency feed (e.g., ETH/USD).
  - **Bend Token Oracle**: alternative token price source for configured assets.
- Price adapters under `src/oracles/` convert yield-bearing token prices:
  - `SDAIPriceAdapter` / `SUSDSPriceAdapter`: apply the savings rate (`chi`) to the underlying stablecoin price.
  - `EETHPriceAdapter`: derives an eETH/USD price from the ETH/USD feed, the weETH/ETH feed, and the weETH/eETH rate provider.

Oracle configuration is restricted to `ORACLE_ADMIN_ROLE`.

## 8. Security Invariants and Controls

The architecture enforces the following invariants:

1. **Storage isolation and module trust**: only trusted proxies can reach `PoolManager.dispatch`; modules execute via delegatecall against the same storage.
2. **Reentrancy protection**: shared `reentrancyLock` via `nonReentrant` on state-changing entry points; flash-loan ERC20 is intentionally exempt per its design.
3. **Transfer accounting checks**: `VaultLogic` verifies actual balance deltas around token transfers and keeps `availableLiquidity` separate from bid escrow (`totalBidAmout`).
4. **Group isolation**:
   - borrow/withdraw/supply-mode changes validate per-group health factors;
   - cross liquidation eligibility, debt calculation, and repayment are scoped to the collateral's `classGroup`;
   - isolate loans use the NFT asset's `classGroup`.
5. **Isolate ownership and auction controls**: isolate borrow/repay/redeem validate NFT ownership; auctions enforce bid thresholds, auction duration, bidder consistency, and bid escrow accounting.
6. **Yield fine accounting**: unstake fines are tracked globally (`totalUnstakeFine` / `claimedUnstakeFine`) and remaining yield is zeroed when fully consumed by a fine.
7. **Risk limits**: supply/borrow caps, yield caps, asset/pool/global pauses, freeze flags, LTV and liquidation thresholds.
8. **Oracle integrity**: stale or zero prices are rejected; source types are explicitly configured per asset.
9. **Authorization**: on-behalf actions require `msgSender == onBehalf` or an authorized operator; admin-only functions are gated by ACL roles.

Related security review and audit materials:

- [Security Review](./SECURITY-REVIEW.md)
- [Audits](../audits/)

## 9. Deployment, Configuration, and Operations

- **Development/testing**: Foundry (`foundry.toml`), with integration, unit, yield, and fork test suites under `test/`.
- **Deployment scripts**: `script/` contains deployments for core pool contracts, pool configuration, yield staking contracts, price adapters, module installation, upgrades, and queries (see `script/README.md`).
- **Network configuration**: `config/` contains JSON network configuration and `ConfigLib.sol` helpers.
- **Module installation/upgrades**: `script/InstallModule.s.sol` and `script/UpgradeContract.s.sol` interact with `Installer` and `PoolManager`.
- **Storage safety**: the repository documents storage-layout snapshot/CI checks and requires storage-layout verification for upgrades.

## 10. Source Directory Map

| Path | Purpose |
|------|---------|
| `src/PoolManager.sol` | Core storage hub and module dispatcher |
| `src/AddressProvider.sol` | Protocol-wide address registry |
| `src/ACLManager.sol` | Role-based access control |
| `src/PriceOracle.sol` | Unified asset price oracle |
| `src/base/` | Storage, dispatcher base, module base, proxy |
| `src/modules/` | User-facing service modules (vault, lending, liquidation, yield, flash loan, config, lens, installer) |
| `src/libraries/logic/` | Stateless business logic libraries used by modules |
| `src/libraries/types/` | Storage, input, and result data structures |
| `src/libraries/math/` | Wad/ray and percentage math, share utilities |
| `src/libraries/helpers/` | Constants, errors, events, sorting helpers |
| `src/irm/` | Interest rate model implementations |
| `src/oracles/` | Price adapters for yield-bearing assets |
| `src/yield/` | Yield staking base, registry, accounts, and protocol integrations |
| `src/migrations/` | V1 → V2 migration contracts |
| `script/` | Foundry deployment/configuration scripts |
| `config/` | Network configuration and config parsing helpers |
| `test/` | Integration, unit, yield, and fork tests |
| `docs/` | Architecture and security documentation |
