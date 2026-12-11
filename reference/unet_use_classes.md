# Select classes for training from `use_classes`

`use_classes` (usually in the train `.yml`) lists a subset of the
model's `classes` to train on, so data can be prepped once with a
complete set of classes and trained on fewer. Pixels in the excluded
classes are treated as unlabeled: they're left out of training,
validation, and test assessment, and the model can't predict those
classes. Defaults to `classes`.

## Usage

``` r
unet_use_classes(config, patches_dir)
```

## Arguments

- config:

  Model config, with train config merged in

- patches_dir:

  Directory with prepped patches (`set1`, `set2`, ...)

## Value

List of

- classes:

  classes to train on, in prepped order

- label_map:

  for each prepped label (0 to n - 1), its new label, or 255 if
  excluded; NULL if all classes are used
