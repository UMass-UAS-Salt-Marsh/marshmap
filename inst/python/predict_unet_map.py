"""
Predict U-Net on map patches for wall-to-wall mapping.

Memory-maps the normalized input stack from do_unet_prep_map, cuts overlapping
patches on the fly, predicts in batches, averages overlapping predictions, and
writes the predicted class (and optionally probabilities) as raw rasters.
Supports both categorical and ordinal regression (CORN) models.
Called from R via reticulate.
"""

import torch
import numpy as np
import json
import os
import segmentation_models_pytorch as smp


def corn_probabilities(logits):
    """Convert CORN ordinal logits to per-class probabilities.

    CORN (Conditional Ordinal Regression with Neural Networks) uses K-1
    conditional logits for K classes. Each sigmoid(logit_k) gives the
    conditional probability P(y > k | y >= k).

    Args:
        logits: (batch, K-1, H, W) tensor of CORN logits

    Returns:
        probs: (batch, K, H, W) tensor of per-class probabilities
    """
    cond_probs = torch.sigmoid(logits)                         # P(y > k | y >= k)
    B, Km1, H, W = cond_probs.shape
    K = Km1 + 1

    # Cumulative: P(y >= k) = product of conditional probs for j < k
    # P(y >= 0) = 1 (always)
    cum_ge = torch.ones(B, K, H, W, device=logits.device)
    for k in range(1, K):
        cum_ge[:, k] = cum_ge[:, k - 1] * cond_probs[:, k - 1]

    # Per-class: P(y = k) = P(y >= k) - P(y >= k+1)
    probs = torch.zeros(B, K, H, W, device=logits.device)
    for k in range(K - 1):
        probs[:, k] = cum_ge[:, k] - cum_ge[:, k + 1]
    probs[:, K - 1] = cum_ge[:, K - 1]                        # last class

    return probs


def model_channels(model_names, data_names, n_channels, in_channels, source):
    """Indices of the model's channels in the data (None = use all), checking the count

    model_names: channel_names from the model config (None for models trained on all channels)
    data_names: channel_names from the patches' metadata (None for data prepped before use_orthos)
    """
    if model_names is None:
        if n_channels != in_channels:
            raise ValueError(f"Model expects {in_channels} channels but {source} has {n_channels}")
        return None
    if data_names is None:
        raise ValueError(f"Model was trained on selected channels (use_orthos), but {source} has no "
                         "channel_names. Rerun the prep for these patches.")
    missing = [n for n in model_names if n not in data_names]
    if missing:
        raise ValueError(f"Channels the model was trained on are missing from {source}: {missing}")
    idx = [data_names.index(n) for n in model_names]
    if len(idx) != in_channels:
        raise ValueError(f"Model expects {in_channels} channels but channel_names selects {len(idx)}")
    return idx


def edge_weights(patch_size, use_distance_weights):
    """Per-pixel weight for averaging overlapping patches (H, W), float32

    With distance weighting, weight = distance to the nearest patch edge, normalized: center pixels
    get 1, edge pixels approach (but never reach) 0, so every pixel gets some weight.
    """
    if not use_distance_weights:
        return np.ones((patch_size, patch_size), dtype=np.float32)
    if patch_size % 2 != 0:
        raise ValueError(f'patch_size must be even for distance weighting (got {patch_size})')
    half = patch_size // 2
    ramp = np.concatenate([np.arange(1, half + 1), np.arange(half, 0, -1)]) / half
    return np.minimum.outer(ramp, ramp).astype(np.float32)


def forward_with_retry(model, batch_tensor, start, n_retries=2):
    """Run model(batch_tensor), retrying on intermittent cuDNN failures

    CUDNN_STATUS_EXECUTION_FAILED shows up occasionally on the cluster GPUs and doesn't recur on
    rerun. On a cuDNN error, free cached GPU memory and retry the batch; the last retry runs with
    cuDNN disabled (native PyTorch kernels: slower, but sidesteps cuDNN). Other errors are raised.
    """
    for attempt in range(n_retries + 1):
        try:
            with torch.backends.cudnn.flags(enabled=(attempt < n_retries)):
                return model(batch_tensor)
        except RuntimeError as e:
            if 'cudnn' not in str(e).lower() or attempt == n_retries:
                raise
            print(f'  cuDNN error at patch {start} (attempt {attempt + 1}): {e}')
            print('  Retrying' + (' with cuDNN disabled' if attempt + 1 == n_retries else '') + '...')
            torch.cuda.synchronize()
            torch.cuda.empty_cache()


def predict_unet_map(patches_dir, model_weights, config_path, batch_size=64, requirecuda=True,
                     use_distance_weights=True, write_probs=False, strip_cells=50_000_000):
    """
    Predict a wall-to-wall map from the prepped input stack.

    Reads the normalized stack written by do_unet_prep_map (memory-mapped), cuts
    overlapping patches on the fly, predicts each batch with every model, and
    accumulates edge-weighted class probabilities into whole-raster accumulators.
    Overlapping predictions are averaged, and the argmax is written out. Memory
    use is about (num_classes + 1) * 4 bytes per cell, independent of the patch
    overlap.

    Handles both categorical (softmax) and ordinal (CORN) models. For ensembles,
    per-class probabilities are averaged across models regardless of model type,
    then argmax is taken.

    Outputs, in patches_dir (all raw, C order, little-endian):
        <SITE>_map_preds.bin   uint8 (rows, cols): 0-based class index, 255 = nodata
        <SITE>_map_probs.bin   float32 (rows, cols, classes), NaN = nodata (only if write_probs)

    Args:
        patches_dir: Directory with map stack, valid mask, patch origins, and metadata
        model_weights: Path to .pth weights file (or list of paths for ensemble)
        config_path: Path to model config JSON (from training)
        batch_size: Number of patches per GPU batch
        requirecuda: If True, fail if CUDA isn't available
        use_distance_weights: If True, weight pixels by distance to patch edge when averaging
        write_probs: If True, also write averaged class probabilities
        strip_cells: Cells per strip when writing outputs

    Returns:
        Number of valid (mapped) cells
    """

    # Load model config
    with open(config_path, 'r') as f:
        config = json.load(f)

    cuda_available = torch.cuda.is_available()
    print(f'CUDA available: {cuda_available}')
    if requirecuda and not cuda_available:
        raise RuntimeError("CUDA is not available but requirecuda=True. "
                           "Check GPU allocation and driver/module setup.")
    device = torch.device('cuda' if cuda_available else 'cpu')
    print(f'Using device: {device}')

    use_ordinal = config.get('use_ordinal', False)
    num_classes = config['num_classes']

    if use_ordinal:
        print(f'Model mode: ORDINAL REGRESSION (CORN, {num_classes} classes, {num_classes - 1} thresholds)')
    else:
        print(f'Model mode: CATEGORICAL ({num_classes} classes)')

    # Load map metadata
    meta_path = os.path.join(patches_dir, 'map_metadata.json')
    with open(meta_path, 'r') as f:
        map_meta = json.load(f)

    if map_meta.get('format') != 2:
        raise ValueError(f'Map patches in {patches_dir} are in an old format. Rerun unet_prep_map.')

    site = map_meta['site'].upper()
    rows, cols = map_meta['n_rows_rast'], map_meta['n_cols_rast']
    n_channels = map_meta['n_channels']
    patch_size = map_meta['patch_size']

    # Open stack and valid mask (memory-mapped; read on demand)
    stack_path = os.path.join(patches_dir, map_meta['stack_file'])
    print(f'Opening stack {stack_path} ({cols} x {rows}, {n_channels} channels)...')
    stack = np.memmap(stack_path, dtype='<f4', mode='r', shape=(rows, cols, n_channels))
    valid = np.memmap(os.path.join(patches_dir, map_meta['valid_file']), dtype='u1', mode='r',
                      shape=(rows, cols))
    idx = model_channels(config.get('channel_names'), map_meta.get('channel_names'),
                         n_channels, config['in_channels'], stack_path)
    if idx is not None:
        print(f'  Using {len(idx)} of {len(map_meta["channel_names"])} channels (use_orthos)')
    in_channels = config['in_channels']

    # Patch origins (0-based top-left), dropping patches with no valid cells
    origins = np.loadtxt(os.path.join(patches_dir, 'patch_origins.csv'), delimiter=',',
                         skiprows=1, dtype=np.int64, ndmin=2)           # columns: col, row
    keep = [valid[r0:r0 + patch_size, c0:c0 + patch_size].any() for c0, r0 in origins]
    n_all = len(origins)
    origins = origins[np.array(keep, dtype=bool)]
    n_patches = len(origins)
    print(f'  {n_patches} of {n_all} patches have valid cells')

    # Load models
    if isinstance(model_weights, str):
        model_weights = [model_weights]
    n_models = len(model_weights)
    print(f'Predicting with {n_models} model(s)')
    model_classes = num_classes - 1 if use_ordinal else num_classes        # ordinal uses K-1 output channels
    models = []
    for weights_path in model_weights:
        model = smp.Unet(
            encoder_name=config['encoder_name'],
            encoder_weights=None,                               # weights loaded from file
            in_channels=in_channels,
            classes=model_classes
        )
        state_dict = torch.load(weights_path, map_location=device, weights_only=True)
        model.load_state_dict(state_dict)
        models.append(model.to(device).eval())
        print(f'  Loaded {os.path.basename(weights_path)}')

    # Accumulators: weighted sum of probabilities, and sum of weights
    ew = edge_weights(patch_size, use_distance_weights)
    acc = np.zeros((num_classes, rows, cols), dtype=np.float32)
    wsum = np.zeros((rows, cols), dtype=np.float32)
    print(f'Accumulators: {acc.nbytes / 1e9 + wsum.nbytes / 1e9:.1f} GB')

    progress_path = os.path.join(patches_dir, 'progress.txt')
    with open(progress_path, 'w') as progress_file, torch.no_grad():
        for start in range(0, n_patches, batch_size):
            end = min(start + batch_size, n_patches)
            batch_origins = origins[start:end]

            # Cut patches: (batch, C, H, W), zero-padded if the raster is smaller than a patch
            batch = np.zeros((end - start, in_channels, patch_size, patch_size), dtype=np.float32)
            extents = []
            for j, (c0, r0) in enumerate(batch_origins):
                block = stack[r0:r0 + patch_size, c0:c0 + patch_size]  # (h, w, C)
                if idx is not None:
                    block = block[..., idx]
                h, w = block.shape[:2]
                batch[j, :, :h, :w] = block.transpose(2, 0, 1)
                extents.append((r0, c0, h, w))
            batch_tensor = torch.from_numpy(batch).to(device)

            # Average probabilities across models
            probs = None
            for model in models:
                logits = forward_with_retry(model, batch_tensor, start)
                p = corn_probabilities(logits) if use_ordinal else torch.softmax(logits, dim=1)
                probs = p if probs is None else probs + p
            probs = (probs / n_models).cpu().numpy()            # (batch, K, H, W)

            # Weighted accumulation into the full raster
            for j, (r0, c0, h, w) in enumerate(extents):
                wt = ew[:h, :w]
                acc[:, r0:r0 + h, c0:c0 + w] += probs[j, :, :h, :w] * wt
                wsum[r0:r0 + h, c0:c0 + w] += wt

            if (end % (batch_size * 10) == 0) or (end == n_patches):
                msg = f'  Processed {end} / {n_patches} patches'
                print(msg)
                progress_file.write(msg + '\n')
                progress_file.flush()

    del models, stack
    if cuda_available:
        torch.cuda.empty_cache()

    # Average, argmax, and write outputs a strip at a time
    preds_path = os.path.join(patches_dir, f'{site}_map_preds.bin')
    probs_path = os.path.join(patches_dir, f'{site}_map_probs.bin')
    if not write_probs and os.path.exists(probs_path):
        os.remove(probs_path)                                    # don't leave stale probabilities around
    print(f'\nWriting predictions to {preds_path}...')
    strip_rows = max(1, strip_cells // (cols * num_classes))
    n_valid = 0
    with open(preds_path, 'wb') as fpred, (open(probs_path, 'wb') if write_probs else open(os.devnull, 'wb')) as fprob:
        for r in range(0, rows, strip_rows):
            r1 = min(r + strip_rows, rows)
            ok = (valid[r:r1] != 0) & (wsum[r:r1] > 0)
            p = acc[:, r:r1] / np.where(wsum[r:r1] > 0, wsum[r:r1], 1)    # (K, h, cols)
            pred = np.argmax(p, axis=0).astype(np.uint8)
            pred[~ok] = 255
            fpred.write(pred.tobytes())
            n_valid += int(ok.sum())
            if write_probs:
                p = p.transpose(1, 2, 0)                         # (h, cols, K)
                p[~ok] = np.nan
                fprob.write(np.ascontiguousarray(p, dtype='<f4').tobytes())

    print(f'Prediction complete: {n_patches} patches, {n_models} model(s), {n_valid / 1e6:.1f} M valid cells')
    return n_valid
