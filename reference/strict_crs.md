# Turn terra's "CRS do not match" warnings into errors

A backstop around spatial operations: terra warns and carries on when
CRSs differ, which silently gives garbage. This makes any such warning
fatal.

## Usage

``` r
strict_crs(expr)
```

## Arguments

- expr:

  Expression to evaluate

## Value

The value of `expr`
