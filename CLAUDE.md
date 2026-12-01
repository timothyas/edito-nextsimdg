# CLAUDE.md

## Environment Rules

General headline rules:
- Prefer installing packages from conda-forge over pip if possible

When running on Olivia HPC machine (environment variable $nickname="olivia"):
- You absolutely must follow Sigma2's official AI use policy given
  [here](https://www.sigma2.no/policy-agentic-ai-tools-hpc-systems)
- Do not run heavy commands on the login nodes
- There is no `conda run`/`conda activate`: the env is a Tykky
  container
- Read `environment/olivia/README.md` (especially "Olivia specifics") before
  submitting jobs: partitions, the devel QOS, and x86_64 vs aarch64 nodes
- Compute nodes cannot see Claude's `/tmp` scratchpad. Put files that jobs read
  or write under `${PROJECTWORK}`
- `$WORK/nextsimdg` is the model clone that every build compiles. Do not change
  its checked-out branch. Build other commits into a separate `build-*` directory,
  and make sure the user does not switch branches while a build is running

## Model Rules

- Follow the "Model notes" in `README.md`

## Software Rules

- Prefer staying in xarray natively rather than dropping to numpy, unless absolutely necessary.
    * Do not extract a numpy array from xarray unless explicitly told to do so or
      unless absolute performance is necessary.
    * Instead, use the named dimensions of xarray Datasets and DataArrays. This is
      one of the main purposes of xarray.
    * Do not manually loop over dimensions when xarray can naturally broadcast
      (and arrays fit in memory)
- Avoid writing excessive comments, and instead write readable code with
  intuitive variable names
- Write human readable code while limiting the number of added lines of code

## Permissions

- Never use git commands that are not read-only unless explicitly instructed to do so
