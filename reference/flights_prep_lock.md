# Take the per-site lock for flights_prep, or stop

`flights_prep` writes fixed-name temporary files
(`all_miss_<SITE>000.tif`), so two runs for the same site at once (e.g.,
duplicate batch jobs) clobber each other. The lock is a directory, as
`dir.create` is atomic. A lock left by a crashed job must be removed by
hand; the error message says where it is and who made it.

## Usage

``` r
flights_prep_lock(lock, site)
```

## Arguments

- lock:

  Path to the lock directory

- site:

  Site, for the error message
