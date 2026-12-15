# Map 0-based U-Net predictions and labels to factors of the original classes

Used by
[`unet_predict()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_predict.md)
and
[`unet_perm_importance()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_perm_importance.md)
so both build confusion matrices from the same factors.

## Usage

``` r
unet_class_factors(preds, labels, original_classes)
```

## Arguments

- preds:

  Vector of 0-based predicted classes for labeled pixels

- labels:

  Vector of 0-based true labels for the same pixels

- original_classes:

  Original class numbers, in model order

## Value

List of `predictions` and `labels`, factors with levels
`original_classes`
