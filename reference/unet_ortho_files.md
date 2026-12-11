# Clean up the list of orthos in a U-Net config

Adds `.tif` to any ortho name that's missing it, and checks that all
orthos exist in the site's flights directory, reporting every missing
file at once so a typo fails at the start of a run, not partway through.

## Usage

``` r
unet_ortho_files(orthos, fpath = NULL)
```

## Arguments

- orthos:

  Vector (or list, as read from YAML) of ortho file names

- fpath:

  Flights directory for the site. If NULL, just add `.tif`; don't check
  that files exist.

## Value

Character vector of ortho file names, all ending in `.tif`
