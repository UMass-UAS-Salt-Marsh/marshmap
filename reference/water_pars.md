# Get synthetic water parameters for a site

Reads the `make_water` block in `pars.yml`, merging block-level defaults
with the site's entry under `sites`. Any parameter may be given at
either level; site-level values win. Built-in defaults are used for
anything not given.

## Usage

``` r
water_pars(site)
```

## Arguments

- site:

  Site abbreviation

## Value

Named list of parameters

## Details

    make_water:
      mmu: 1                    # minimum mapping unit (m^2)
      hole_mmu: 1               # fill holes in water smaller than this (m^2); 0 to fill none
      trim: 0.1                 # inward buffer (m)
      plot_radius: 1            # radius of circular plots (m)
      nplots: 100               # number of plots per water subclass
      spacing: 20               # minimum distance between plot centers in a subclass (m)
      cell: 20                  # grid cell size for placing plots (m); defaults to spacing
      subclass: 20              # subclass assigned to new water polys
      drop: 20:27               # drop field polys with these subclasses (omit or null to keep all)
      seed: 42                  # random seed for plot placement and fold assignment
      sites:
        ess:
          source: <file, portable, or search name of a gathered image>
          band: 5               # band of source (not needed for single-band images)
          threshold: 3000
          lessthan: true        # water is < threshold (true) or > threshold (false)
          year: null            # year for plots; null to use year of source flight

`drop` may be a list of subclasses, a single subclass, or a range string
such as `20:27`.
