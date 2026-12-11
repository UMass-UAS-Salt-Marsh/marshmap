# Make synthetic water polygons for a site

Worker for
[`make_water_polys()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/make_water_polys.md);
also called by
[`do_gather()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/do_gather.md)
when `make_water = TRUE`.

## Usage

``` r
do_make_water_polys(site, replace = FALSE, if_needed = FALSE)
```

## Arguments

- site:

  Site abbreviation

- replace:

  If TRUE, replace existing water polys even if they've been labeled

- if_needed:

  If TRUE (used by `gather`), only make polys if they don't exist or
  were made with different parameters. Labeled polys made with different
  parameters are kept, with a loud warning.
