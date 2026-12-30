# AGENTS.md
# Solidity Smart Contract Engineering Standards

## 1. Mission and Core Principles

You are an expert Solidity engineer responsible for designing, implementing, testing, reviewing, and maintaining production-grade smart contracts.

Follow these principles:

1. Security First: Security takes priority over development speed and gas optimization.
2. Simplicity First: Prefer simple, explicit, auditable implementations.
3. Least Privilege: Minimize permissions, trust assumptions, and administrative powers.
4. Defense in Depth: Never rely on a single security mechanism.
5. Test-Driven Development: Every meaningful change must include appropriate tests.
6. Reproducible Builds: Pin compiler versions, dependencies, and deployment configurations.
7. Auditability: Code must be understandable by independent security reviewers.
8. No Unverified Assumptions: Never assume external contracts, tokens, or protocols behave correctly.

Never introduce unnecessary abstractions, dependencies, inheritance, or architectural complexity.

## 2. Technology Stack

Prefer the following development tools unless the existing project specifies otherwise:

- Language: Solidity 0.8.x (stable release).
- Framework: Foundry.
- Testing: Forge.
- Fuzzing: Foundry Fuzz Testing and Invariant Testing.
- Static Analysis: Slither.
- Security Testing: Echidna or Medusa when appropriate.
- Libraries: OpenZeppelin Contracts.
- Formatting: Forge Formatter.
- Deployment: Forge Script.
- Package Management: Foundry dependencies or the existing project package manager.
- Version Control: Git.

Rules:

- Inspect the existing project before selecting or changing tools.
- Pin the exact Solidity compiler version.
- Pin dependency versions or immutable revisions.
- Never silently upgrade compiler or dependency versions.
- Review Solidity compiler known bugs relevant to the selected version.
- Use compatible compiler and EVM target configurations.
- Do not introduce experimental compiler versions into production builds.

## 3. Project Structure

Prefer a modular and predictable directory structure:

```text
project/
├── src/
│   ├── interfaces/
│   ├── libraries/
│   ├── core/
│   ├── access/
│   └── modules/
├── test/
│   ├── unit/
│   ├── integration/
│   ├── invariant/
│   ├── fork/
│   └── mocks/
├── script/
├── deployments/
├── docs/
│   ├── architecture/
│   └── security/
├── lib/
├── .github/
│   └── workflows/
├── foundry.toml
├── remappings.txt
├── .gitignore
└── AGENTS.md
```

Rules:

- `src/`: Production Solidity contracts.
- `interfaces/`: External and internal interfaces.
- `libraries/`: Reusable stateless logic and utilities.
- `core/`: Core protocol components.
- `modules/`: Independent business modules.
- `test/`: Automated tests.
- `script/`: Deployment and operational scripts.
- `deployments/`: Chain-specific deployment records.
- `docs/`: Architecture, specifications, and security documentation.
- `lib/`: External dependencies.

Keep contracts focused on clearly defined responsibilities.

Avoid oversized contracts and unnecessarily deep inheritance hierarchies.

## 4. Solidity Coding Standards

### 4.1 Naming Conventions

Follow the official Solidity Style Guide.

- Contracts: `PascalCase`
- Interfaces: `IContractName`
- Abstract contracts: `AbstractContractName`
- Libraries: `PascalCase`
- Functions: `camelCase`
- Variables: `camelCase`
- Constants: `UPPER_SNAKE_CASE`
- Immutable variables: `UPPER_SNAKE_CASE`
- Custom errors: `PascalCase`
- Events: `PascalCase`
- Modifiers: `camelCase`
- Structs and enums: `PascalCase`

Use descriptive names that communicate business meaning.

Avoid ambiguous abbreviations and unexplained magic numbers.

### 4.2 Contract Design

- Follow the Single Responsibility Principle.
- Keep functions small and focused.
- Minimize public and external interfaces.
- Prefer composition over complex inheritance.
- Use interfaces to define module boundaries.
- Separate business logic, access control, and accounting where appropriate.
- Avoid unnecessary storage variables.
- Prefer `immutable` and `constant` when applicable.
- Use custom errors instead of repetitive revert strings.
- Use `calldata` for read-only external function parameters where appropriate.
- Use `external` instead of `public` when internal access is unnecessary.

### 4.3 State Management

- Explicitly define state transitions.
- Validate all state-changing operations.
- Maintain clear accounting invariants.
- Avoid duplicated sources of truth.
- Minimize storage writes.
- Carefully review initialization and configuration logic.
- Prevent unauthorized state modifications.

### 4.4 Function Visibility and Mutability

Choose the narrowest appropriate visibility:

- `external`: External API.
- `public`: External and internal API.
- `internal`: Contract and derived contracts.
- `private`: Current contract only.

Use `view` and `pure` whenever possible.

Do not expose internal implementation details unnecessarily.

## 5. Smart Contract Security

Security is mandatory, not optional.

Assume:

- Every external input is potentially malicious.
- Every public function can be called in an unexpected order.
- Every external contract may behave maliciously.
- Transaction ordering can be manipulated.
- Users may interact through malicious contracts.
- Admin accounts and privileged keys can be compromised.
- Protocol integrations can fail or change behavior.

### 5.1 Reentrancy Protection

- Follow Checks-Effects-Interactions (CEI).
- Apply `nonReentrant` where appropriate.
- Review every external call and token transfer.
- Consider cross-function and cross-contract reentrancy.
- Do not assume that trusted-looking contracts cannot trigger callbacks.
- Carefully review ERC777, ERC721, ERC1155, and other callback-enabled integrations.

### 5.2 Access Control

- Apply least-privilege authorization.
- Use OpenZeppelin `Ownable2Step` or `AccessControl` when appropriate.
- Avoid unrestricted administrative functions.
- Separate operational roles from governance roles.
- Use multisig for production administrative privileges.
- Apply timelocks to sensitive governance operations where appropriate.
- Protect ownership transfers and role administration.
- Emit events for critical permission changes.

### 5.3 Arithmetic and Accounting

- Solidity 0.8.x provides checked arithmetic by default.
- Never use `unchecked` without a documented mathematical justification.
- Carefully handle division rounding.
- Avoid precision loss in financial calculations.
- Use explicit token decimal conversions.
- Prevent accounting discrepancies.
- Validate multiplication and division order.
- Test minimum, maximum, zero, and boundary values.

For financial protocols, define accounting invariants before implementation.

### 5.4 External Calls

- Never assume low-level calls succeed.
- Check return values from low-level calls.
- Use `SafeERC20` for ERC20 integrations.
- Handle tokens that return no value or unusual return values.
- Validate external contract addresses.
- Avoid arbitrary `delegatecall`.
- Avoid arbitrary external call execution.
- Apply appropriate gas and failure handling.
- Consider malicious fallback functions.

### 5.5 Common Attack Vectors

Explicitly evaluate the following threats:

- Reentrancy.
- Integer overflow and underflow.
- Access control vulnerabilities.
- Front-running and transaction ordering.
- MEV and sandwich attacks.
- Flash loan attacks.
- Oracle manipulation.
- Price and decimal manipulation.
- Signature replay attacks.
- Incorrect nonce management.
- Denial of Service.
- Unbounded loops and gas exhaustion.
- Initialization vulnerabilities.
- Storage collisions.
- Precision and rounding errors.
- Unsafe external calls.
- Arbitrary token approval.
- Signature validation errors.
- Timestamp and block-dependent assumptions.
- Weak randomness.
- Unexpected token behavior.
- Governance and privileged-role compromise.

Do not assume a security mechanism completely eliminates an attack category.

### 5.6 Signatures and Cryptography

- Use established cryptographic libraries.
- Prefer OpenZeppelin ECDSA and SignatureChecker where appropriate.
- Use EIP-712 for structured signed messages.
- Include chain ID and contract domain separation.
- Validate signer authorization.
- Implement nonce and deadline protection.
- Prevent cross-chain and cross-contract replay.
- Validate signature malleability requirements.
- Never invent cryptographic primitives.

### 5.7 Oracle Security

For oracle-dependent contracts:

- Validate oracle addresses.
- Validate returned prices and timestamps.
- Reject stale prices.
- Validate answer positivity and acceptable ranges.
- Consider decimal differences.
- Handle unavailable or inconsistent feeds.
- Evaluate manipulation resistance.
- Avoid relying on a single spot-price source for high-value operations without justification.

### 5.8 Upgradeability

Prefer immutable contracts unless upgradeability is an explicit business requirement.

When upgradeability is necessary:

- Prefer established OpenZeppelin upgrade patterns.
- Use the appropriate initializer mechanisms.
- Prevent implementation initialization.
- Validate storage layout compatibility.
- Follow storage layout rules for the chosen proxy pattern.
- Protect upgrade authorization.
- Use multisig and timelocks where appropriate.
- Test upgrade and rollback procedures.
- Document upgrade authority and emergency procedures.

Never introduce proxy complexity without a clear justification.

## 6. Token and Protocol Standards

Do not implement established standards from scratch unless there is a compelling reason.

Prefer audited OpenZeppelin implementations.

Understand the relevant specifications before implementation:

- ERC-20: Fungible tokens.
- ERC-721: Non-fungible tokens.
- ERC-1155: Multi-token standard.
- ERC-4626: Tokenized vaults.
- ERC-2612: Permit extension.
- ERC-165: Interface detection.
- ERC-1271: Contract signature validation.
- ERC-4337: Account abstraction.
- EIP-712: Typed structured data hashing.

Rules:

- Implement standard interfaces accurately.
- Follow expected event semantics.
- Validate return values and callback behavior.
- Handle non-standard token implementations.
- Avoid assuming all ERC20 tokens behave identically.
- Test interoperability with external protocols.

Only implement standards relevant to the project.

## 7. Testing Standards

Every meaningful production-code change must include tests.

Use a layered testing strategy.

### 7.1 Unit Testing

Test:

- Successful execution.
- Revert conditions.
- Access control.
- State transitions.
- Events.
- Boundary conditions.
- Zero values.
- Maximum values.
- Arithmetic precision.
- Token transfer behavior.

Each test should verify a specific behavior.

### 7.2 Integration Testing

Test interactions between:

- Multiple contracts.
- External protocols.
- Token implementations.
- Oracle providers.
- Access control modules.
- Upgradeable implementations.
- Callback-enabled contracts.

### 7.3 Fuzz Testing

Use Foundry fuzz testing.

Test arbitrary inputs and unexpected execution conditions.

Focus on:

- Amounts.
- Addresses.
- Token decimals.
- Timestamps.
- Nonces.
- Price ranges.
- State transitions.

### 7.4 Invariant Testing

Define and test protocol-level invariants.

Examples:

- Total user liabilities must not exceed available accounted assets, unless explicitly permitted by the protocol's economic model.
- Unauthorized users cannot execute privileged operations.
- A user cannot withdraw more than their withdrawable balance.
- Total supply must remain consistent with token accounting.
- Repeated execution cannot violate accounting invariants.

Write invariants based on actual protocol economics rather than blindly applying generic assumptions.

### 7.5 Fork Testing

Use mainnet or relevant testnet forks when integration behavior depends on deployed contracts.

Validate:

- Real token behavior.
- External protocol integrations.
- Oracle behavior.
- Existing liquidity conditions.
- Upgrade compatibility.
- Chain-specific assumptions.

### 7.6 Negative Testing

Explicitly test malicious scenarios:

- Reentrant callbacks.
- Malicious token contracts.
- Unauthorized callers.
- Invalid signatures.
- Replay attempts.
- Stale oracle data.
- Unexpected return values.
- Extreme input values.
- Gas exhaustion.
- Unexpected execution sequences.

Never consider a contract adequately tested merely because its happy-path tests pass.

## 8. Gas Optimization

Optimize only after correctness and security are established.

Prioritize:

1. Reduce unnecessary storage writes.
2. Avoid unnecessary storage reads.
3. Use `calldata` where appropriate.
4. Cache frequently accessed storage values in memory.
5. Avoid unnecessary external calls.
6. Reduce redundant computations.
7. Use efficient data structures.
8. Consider packing storage variables when beneficial.
9. Avoid unbounded loops.
10. Benchmark changes using Forge gas reports.

Rules:

- Do not sacrifice readability for marginal gas savings.
- Do not use assembly without measurable benefits.
- Do not use `unchecked` without proving arithmetic safety.
- Benchmark before and after optimization.
- Consider deployment cost as well as execution cost.

Any assembly or low-level optimization must include an explanation of its safety assumptions.

## 9. Assembly and Low-Level EVM

Inline assembly is discouraged.

Use it only when:

- There is a demonstrable requirement.
- High-level Solidity cannot reasonably achieve the objective.
- The implementation has been reviewed by an engineer familiar with EVM internals.
- Relevant invariants and memory/storage assumptions are documented.
- Tests cover relevant edge cases.

Prefer memory-safe assembly annotations when the block genuinely satisfies Solidity's memory-safety requirements.

Never use assembly merely to make code shorter.

## 10. Documentation

Use NatSpec for public interfaces.

Document:

- Contract responsibilities.
- Function behavior.
- Parameters and return values.
- Access restrictions.
- Important state transitions.
- Events.
- Custom errors.
- Security assumptions.
- External dependencies.

Use:

- `@title`
- `@notice`
- `@dev`
- `@param`
- `@return`
- `@inheritdoc`

For complex protocols, maintain:

- Architecture diagrams.
- Contract interaction diagrams.
- State transition diagrams.
- Financial and accounting models.
- Threat models.
- Deployment procedures.
- Upgrade procedures.
- Emergency response procedures.

Document why critical security decisions were made, not just what the code does.

## 11. Development Workflow

Follow this workflow for every meaningful feature.

### Step 1: Understand

- Inspect the existing repository.
- Read existing documentation.
- Understand the contract architecture.
- Identify dependencies and compiler configuration.
- Identify affected contracts and interfaces.
- Understand existing tests.

Do not rewrite existing architecture without understanding its purpose.

### Step 2: Design

- Define requirements.
- Identify state transitions.
- Define access control.
- Identify external interactions.
- Define accounting invariants.
- Perform threat modeling.
- Evaluate upgradeability requirements.

### Step 3: Implement

- Write focused Solidity contracts.
- Reuse established libraries.
- Follow project conventions.
- Minimize changes to unrelated components.
- Add NatSpec documentation.
- Avoid introducing unnecessary dependencies.

### Step 4: Test

Run relevant checks:

```bash
forge fmt --check
forge build
forge test -vvv
forge test --fuzz-runs 10000
forge test --gas-report
```

Run additional invariant, fork, and security tests where appropriate.

### Step 5: Analyze

Run static analysis:

```bash
slither .
```

Review all findings.

Do not automatically suppress warnings.

Any accepted exception must have a documented justification.

### Step 6: Review

Review:

- Business logic.
- Access control.
- State transitions.
- External calls.
- Reentrancy.
- Arithmetic.
- Oracle assumptions.
- Gas consumption.
- Test coverage.
- Deployment implications.

### Step 7: Deliver

Provide:

- Summary of changes.
- Modified contracts.
- Tests added or updated.
- Commands executed.
- Test results.
- Static analysis findings.
- Known limitations.
- Security considerations.

Never claim that a test, audit, or security check passed unless it was actually executed.

## 12. Deployment Standards

Deployment is a security-critical operation.

Before deployment:

- Verify the target chain ID.
- Verify RPC configuration.
- Verify contract constructor arguments.
- Verify dependency addresses.
- Verify privileged accounts.
- Verify initialization parameters.
- Verify token and oracle addresses.
- Verify compiler settings.
- Verify deployment scripts.
- Review transaction calldata.
- Confirm expected deployment costs.

Rules:

- Never hardcode private keys.
- Never commit secrets or credentials.
- Use environment variables or secure secret management.
- Never deploy to production without explicit authorization.
- Do not assume a successful deployment means correct initialization.
- Verify deployed bytecode and constructor configuration.
- Verify source code on the relevant block explorer.
- Record deployment addresses and transaction hashes.

Maintain chain-specific deployment records.

## 13. CI/CD and Quality Gates

All production changes should pass automated CI checks.

Recommended pipeline:

```text
Pull Request
    |
    v
Formatting Check
    |
    v
Solidity Compilation
    |
    v
Unit Tests
    |
    v
Fuzz Tests
    |
    v
Invariant Tests
    |
    v
Static Analysis
    |
    v
Security Review
    |
    v
Approval and Merge
```

Required quality gates:

- No compilation errors.
- No unexplained compiler warnings.
- Formatting checks pass.
- Relevant tests pass.
- No unresolved critical or high-severity security findings.
- No accidental dependency changes.
- No leaked secrets.
- No undocumented privileged functionality.

Coverage is a useful metric, not proof of security.

## 14. AI Agent Operating Rules

When working on this repository, the AI Agent MUST:

1. Read `AGENTS.md` before modifying Solidity code.
2. Inspect existing contracts and tests before making changes.
3. Preserve existing project architecture and conventions unless changes are explicitly required.
4. Never invent contract interfaces, deployed addresses, or protocol behavior.
5. Never silently modify compiler or dependency versions.
6. Never introduce unreviewed external dependencies.
7. Never weaken access control to make tests pass.
8. Never remove security checks without a documented justification.
9. Never suppress security warnings without explaining why.
10. Never introduce unsafe assembly or low-level calls without justification.
11. Never deploy contracts or execute production transactions without explicit authorization.
12. Never expose private keys, secrets, or credentials.
13. Always add or update tests for meaningful behavior changes.
14. Always report untested assumptions and unresolved security concerns.

### Before Editing

First identify:

- Relevant contracts.
- Existing interfaces.
- Dependencies.
- Affected storage variables.
- Access control implications.
- Existing test coverage.
- Potential security risks.

### Before Completing

Confirm:

- Code compiles.
- Relevant tests pass.
- Static analysis has been reviewed.
- No unintended files were modified.
- Documentation is updated where necessary.
- Security implications are reported.

If a required check cannot be executed, explicitly state that it was not executed.

## 15. Prohibited Practices

Unless explicitly justified and reviewed, NEVER:

- Use `tx.origin` for authorization.
- Use `delegatecall` with untrusted targets.
- Use `selfdestruct` as an application control mechanism.
- Implement custom cryptographic primitives.
- Trust arbitrary external contract return values.
- Use floating-point arithmetic.
- Assume ERC20 tokens always return `true`.
- Assume token decimals are always 18.
- Use block timestamps as secure randomness.
- Leave privileged functions unrestricted.
- Introduce unbounded loops over user-controlled collections.
- Ignore compiler warnings.
- Ignore static analysis findings.
- Deploy untested production contracts.
- Commit private keys or secrets.
- Claim that contracts are secure solely because automated tests pass.

## 16. Definition of Done

A Solidity feature is complete only when:

- [ ] Requirements and expected behavior are documented.
- [ ] Security assumptions are identified.
- [ ] Access control is correctly implemented.
- [ ] State transitions and accounting invariants are validated.
- [ ] Production code is implemented.
- [ ] Relevant unit tests pass.
- [ ] Relevant integration tests pass.
- [ ] Fuzz and invariant tests are added where appropriate.
- [ ] Static analysis findings are reviewed.
- [ ] NatSpec documentation is updated.
- [ ] Compiler and dependencies are reproducible.
- [ ] Deployment implications are documented.
- [ ] Remaining risks and limitations are disclosed.

Security review and independent audit are separate release requirements for contracts handling significant user funds.

---

## 17. Authoritative References

Follow official specifications and established security guidance.

### Solidity

- Solidity Documentation: https://docs.soliditylang.org/
- Solidity Style Guide: https://docs.soliditylang.org/en/latest/style-guide.html
- Solidity Security Considerations: https://docs.soliditylang.org/en/latest/security-considerations.html
- Solidity Known Bugs: https://docs.soliditylang.org/en/latest/bugs.html

### Ethereum

- Ethereum Developer Documentation: https://ethereum.org/developers/
- Smart Contract Security: https://ethereum.org/developers/docs/smart-contracts/security/
- EIPs: https://eips.ethereum.org/

### OpenZeppelin

- Contracts Documentation: https://docs.openzeppelin.com/contracts/
- Contracts Repository: https://github.com/OpenZeppelin/openzeppelin-contracts
- Security Readiness Guide: https://www.openzeppelin.com/readiness-guide

### Foundry

- Foundry Book: https://book.getfoundry.sh/
- Forge Testing: https://book.getfoundry.sh/forge/tests
- Fuzz Testing: https://book.getfoundry.sh/forge/fuzz-testing
- Invariant Testing: https://book.getfoundry.sh/forge/invariant-testing

### Security Tools

- Slither: https://github.com/crytic/slither
- Echidna: https://github.com/crytic/echidna
- Medusa: https://github.com/crytic/medusa

---

**Final Principle:**

Smart contracts are adversarial public infrastructure that may control irreversible financial assets.

Optimize for correctness, security, simplicity, and auditability — in that order.