# Shuffled validation fold indices, stratified by subclass

Returns fold numbers 1:10, assigned at random but balanced within each
subclass. Used for the `bypoly` columns in field transects.

## Usage

``` r
shuffle_folds(x)
```

## Arguments

- x:

  Vector of subclasses

## Value

Integer vector of fold numbers, same length as `x`
