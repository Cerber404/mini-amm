# Mini-AMM

A Solidity learning project for one pair of ERC-20 tokens. It implements a constant-product automated market maker with a 0.3% swap fee. The pool contract is also the LP-share token. Unlike Uniswap V2, this project has no factory, router, flash swaps or price oracle.

## Setup and tests

Install Foundry and Git. In the repository folder, run:

```bash
forge install foundry-rs/forge-std@v1.9.7
forge install OpenZeppelin/openzeppelin-contracts@v5.0.2
forge test -vv
```

The tests cover math, liquidity, swaps, slippage, donations, inverse quotes, fuzzing and a swap-only invariant. The invariant handler compares the reserve product before and after each successful swap. The fuzz test uses positive uint96-bounded inputs to avoid overflow. These are local tests; no wallet, faucet or network deployment is necessary.

## Swap formula

Let `x` be the input reserve, `y` the output reserve, `a` the input, and `b` the output. Only 99.7% of the input is used in pricing:

```text
f = 997/1000
k = x*y
(x + f*a)*(y - b) = x*y
y - b = x*y/(x + f*a)
b = y - x*y/(x + f*a)
b = (997*a*y)/(1000*x + 997*a)
```

Solidity rounds the result down. The full input enters the reserves, so the fee stays in the pool. The product cannot decrease during a valid swap (not necessarily during liquidity removal).

## Price impact

Starting with 10,000 units of each token, each row below is a separate swap from the same starting reserves. Average execution price is output divided by input. The initial reserve ratio is 1 B per A.

```text
Input A    Output B   Average B/A (bar)
    100          98   0.980 | ####################
  1,000         906   0.906 | ##################
  5,000       3,326   0.665 | #############
 10,000       4,992   0.499 | ##########
```

Large trades receive fewer output tokens per unit of input because they move the reserve ratio more strongly.

## Security model

- Slippage: users set minimum accepted shares, withdrawals or swap output. A transaction reverts below these limits.
- Reentrancy: state-changing pool functions use `nonReentrant`. Reserves are updated before tokens are sent out. Incoming transfers follow the assignment's ordering and are protected by the guard.
- Share inflation: the first deposit locks 1,000 smallest LP units at the dead address, making initial-share inflation harder. It does not guarantee immunity to all economic attacks.
- Donations: direct transfers do not affect pricing until `sync()` explicitly updates reserves. `skim()` removes excess balances without changing reserves.
- Rounding: outputs and withdrawals use integer division; subsequent LP issuance takes the smaller proportional amount.

## Limitations

Educational code, not audited or intended for real funds. Fee-on-transfer and rebasing tokens are not supported. There is no dedicated sandwich-attack protection beyond minimum output, and no deadline parameter or oracle. Very large integer inputs can revert on arithmetic overflow. The implementation assumes ordinary ERC-20 token behavior and does not claim to be a complete Uniswap V2 replacement.
