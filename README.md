# FastML: jet classification from offline training to PYNQ-Z1

This project trains offline heavy-flavour classifiers and deploys the DNN on a PYNQ-Z1 through hls4ml, Vitis HLS, Vivado, and PYNQ DMA.

## Verified result

The DNN overlay was built with AMD 2026.2 on Ubuntu 26.04 and tested on a physical PYNQ-Z1. At **50 MHz**, all **1,024 test-jet outputs matched the HLS fixed-point C-simulation reference exactly**.

This confirms deployment consistency, not equivalence to the original floating-point model. Review AUC, light rejection, and separate b/c efficiencies to assess quantization effects. The BDT is currently an offline baseline; its FPGA deployment would use a separate Conifer workflow.

## Project layout

```text
FastML/
├── notebook/
│   ├── Prerequisite_PartI_OpenData_Tutorial.ipynb
│   ├── Prerequisite_PartII_Input_Variables.ipynb
│   ├── FastML_Tutorial_PartI_Offline_Algorithms.ipynb
│   ├── FastML_Tutorial_PartII_hls4ml_Intro.ipynb
│   └── FastML_Tutorial_PartIII_hls4ml_DNN.ipynb
├── outputs/
│   ├── offline_algorithms_basic/
│   ├── hls4ml_introduction/
│   └── hls4ml_dnn_basic/
├── pynq_z1_dma_2026_2/      # working add-five communication example
└── pynq_z1_dnn_deploy/     # DNN wrapper, builds, vectors, board notebook
```

## 1. Input data and features

Original input on the instructor's Mac:

```text
/Users/adminbingxuanliu/Work/SALTOpenData/data/mc-flavtag-ttbar-small.h5
```
You may download it via the CERN opendata portal:https://opendata.cern.ch/record/93940

The file contains jet records, up to 40 tracks per jet, truth hadrons, and event records. Model training uses reconstructed features; truth information supplies the flavour target only. Existing GN2/DL1d outputs are not training features.

The binary target is **b+c versus light**:

- b: truth label 5, target 1.
- c: truth label 4, target 1.
- light: truth label 0, target 0.
- Other flavours and jets without valid tracks are removed.

Only tracks with `valid == True` contribute to summaries. Nonfinite measurements are excluded per summary; remaining missing feature values are imputed with training-set medians.

### The 21 inputs

| Category | Features | Count |
|---|---|---:|
| Jet kinematics | `log(pt / GeV)`, `abs(eta)`, `mass / GeV` | 3 |
| Multiplicity | Number of valid tracks | 1 |
| Track averages | Mean `ptfrac`, `abs(deta)`, `abs(dphi)`, pixel-hit count, SCT-hit count | 5 |
| Signed IP summaries | Mean/min/max of each of the four fields below | 12 |

IP fields:

```text
lifetimeSignedD0
lifetimeSignedZ0SinTheta
lifetimeSignedD0Significance
lifetimeSignedZ0SinThetaSignificance
```

Jet phi is omitted. Signed IP values retain their signs. Feature order is stored with the preprocessing artifacts and must be preserved during inference.

## 2. Explore and train offline

Start with [Prerequisite_PartI_OpenData_Tutorial.ipynb](notebook/Prerequisite_PartI_OpenData_Tutorial.ipynb) to explore the input data.

Run [Prerequisite_PartII_Input_Variables.ipynb](notebook/Prerequisite_PartII_Input_Variables.ipynb) to compare normalized b/c/light distributions and numerical summaries. It shares the training notebook's feature definitions. Its default plot range omits distribution tails only for display and reports the omitted fractions.

Run [FastML_Tutorial_PartI_Offline_Algorithms.ipynb](notebook/FastML_Tutorial_PartI_Offline_Algorithms.ipynb) to train the two classifiers.

- BDT: scikit-learn gradient boosting, 100 trees, maximum depth 3.
- DNN: PyTorch, `21 → 32 → 16 → 1`, ReLU hidden activations, logit output.

Default loading is a contiguous 200,000-jet subset; increase only after checking memory and sample representativeness. Split approximately 60/20/20 by event into training/validation/test. Jets from a single event stay together. For combined datasets, use a globally unique event key rather than assuming eventNumber alone is unique.

Fit imputation and standardization on training data only. Give b, c and light equal total training weight:

```text
weight per jet of flavour f = N_training / (3 × N_training_flavour_f)
```

Consequently, total binary signal weight is twice background weight. Do not add binary class weights on top. Validation loss uses analogous flavour weights; test metrics are unweighted. Working-point thresholds are selected on validation data, then evaluated on test data.

Saved artifacts under `outputs/offline_algorithms_basic/` include:

```text
bdt.joblib             dnn.pt
preprocessing.joblib   metadata.json
splits.npz             test_vectors.npz
```

Load only trusted joblib/PyTorch artifacts. Copy the saved outputs to Linux; the original HDF5 file is not required for conversion or deployment tests using saved vectors.

## 3. Development environments

Mac training/conversion environment: Conda `fastml-hls`, Jupyter kernel `Python (FastML HLS)`. Model restoration and HLS C++ generation were verified there. FPGA builds run on Linux.

On Linux, create a separate environment if necessary:

```bash
conda create -n fastml-hls python=3.11 pip -y
conda activate fastml-hls
python -m pip install \
  hls4ml==1.3.0 quantizers==1.2.2 torch==2.5.1 \
  scikit-learn==1.5.1 numpy matplotlib h5py joblib \
  jupyterlab ipykernel nbformat
python -m ipykernel install --user --name fastml-hls \
  --display-name "Python (FastML HLS)"
python -m pip check
```

The quantizers pin resolves the hls4ml import incompatibility encountered with quantizers 2.0.0. These commands pin the key tested packages, not the entire dependency tree; save `python -m pip freeze` from your working Linux environment for reproducibility.

Install Vivado and Vitis HLS 2026.2 with Zynq-7000/XC7Z020 device support. Generate/import a free Vivado BASIC license for the Linux host. Source the tool environment scripts from your actual installation before launching Jupyter or building:

```bash
which vivado
which vitis_hls
```

The user-confirmed Linux setup is Ubuntu 26.04 with AMD 2026.2. This workflow's success does not imply compatibility with all hls4ml models or board-image versions.

## 4. Generate and check hls4ml C++

### Part II · Learn hls4ml with a small network

Open [FastML_Tutorial_PartII_hls4ml_Intro.ipynb](notebook/FastML_Tutorial_PartII_hls4ml_Intro.ipynb) on macOS or Linux. Follow one neuron and a 4 → 3 → 1 network from PyTorch to generated C++, then compare fixed-point precision and reuse factors. This notebook uses hand-assigned weights and needs no dataset or board. It writes its examples to `outputs/hls4ml_introduction/`.

### Part III · Convert the trained jet classifier

On Linux, open [FastML_Tutorial_PartIII_hls4ml_DNN.ipynb](notebook/FastML_Tutorial_PartIII_hls4ml_DNN.ipynb), select the FastML kernel, and update `PROJECT` to the Linux project directory.

Start with:

```python
RUN_CPP_SIMULATION = True
RUN_SYNTHESIS = False
```

The notebook restores the trained model, checks saved predictions, generates HLS C++, and compares fixed-point outputs with floating-point outputs. Its initial configuration is:

```text
Backend: Vitis
FPGA part: xc7z020clg400-1
Precision: ap_fixed<16,6>
Reuse factor: 4
I/O: io_parallel
Project: fastml_dnn
```

Output project:

```text
outputs/hls4ml_dnn_basic/dnn_16_6_reuse4/
```

The core outputs a logit. Sigmoid is applied in software. Feature construction, imputation and scaling also remain in software.

Inspect prediction differences and task performance before deployment. Use validation data for precision/model tuning and reserve test data for final reporting. This notebook alone produces a core, not a complete PYNQ overlay.

## 5. Optional communication baseline

`pynq_z1_dma_2026_2/` contains the add-five streaming example. Its board test passed unsigned overflow, multiple packet sizes and repeated transfers. Preserve it as a known-working baseline for troubleshooting independently of the DNN.

## 6. Prepare the DNN deployment package

Copy `pynq_z1_dnn_deploy/` alongside `outputs/` on Linux, then:

```bash
cd /your/path/to/FastML/pynq_z1_dnn_deploy
python prepare.py
```

This freezes the generated firmware and creates transport vectors from the first 1,024 saved test jets. It requires 21 inputs and `input_t`/`result_t` equal to `ap_fixed<16,6>`.

Preparation refuses to overwrite `hls/generated/` to prevent accidentally mixing model snapshots and vectors. For a different model/precision, use a fresh deployment directory and rebuild matching references and hardware.

### DMA protocol

```text
CPU: preprocessing + scaling
    ↓
21 uint32 words per jet, low 16 bits = raw fixed-point feature
    ↓ AXI DMA
FPGA: stream wrapper → hls4ml DNN
    ↓ AXI DMA
1 uint32 word per jet, low 16 bits = raw fixed-point logit
    ↓
CPU: signed decode, divide by 1024, sigmoid
```

For input `x`, quantize with `floor(x × 1024)` and encode its low 16 bits as two's complement. Preparation rejects scaled inputs outside [-32,32). Raw float32 bytes are NOT the fixed-point wire representation.

One transfer packet contains a positive integral number of jets. TLAST occurs on the last feature of the last jet; output TLAST occurs on the last logit. The wrapper uses standard `ap_start` control and processes until that packet ends. Malformed packets are unsupported.

## 7. HLS wrapper build

From the deployment directory:

```bash
vitis_hls -f hls/build_hls.tcl
```

Use the same supported HLS launcher that worked on your Linux installation if it differs. The script runs:

1. C simulation, including comparison of the stream wrapper with the direct DNN core.
2. HLS synthesis.
3. RTL co-simulation.
4. Packaged-IP export.

It also produces `vectors/golden_bits.txt`. Continue only after simulation and co-simulation pass.

The updated script generates `simulation_paths.h` for weights/vector paths instead of fragile escaped command-line macros. Use Linux paths without whitespace, quotes or backslashes.

## 8. Vivado integration and bitstream

Board definitions used:

https://github.com/cathalmccabe/pynq-z1_board_files

The repository layout should include:

```text
pynq-z1_board_files/pynq-z1/1.0/board.xml
pynq-z1_board_files/pynq-z1/1.0/preset.xml
pynq-z1_board_files/pynq-z1/1.0/part0_pins.xml
```

Pass the repository ROOT, not board.xml:

```bash
vivado -mode batch -source vivado/build.tcl \
  -tclargs /your/path/to/pynq-z1_board_files
```

The build script includes the fixes established during testing:

- Register the board repository before project creation.
- Search the internal board identifier case-insensitively and print diagnostics.
- Use the PYNQ-Z1 preset, not a Z2 preset.
- Explicitly connect both DMA memory masters through an AXI interconnect to PS HP0.
- Connect clocks through FCLK0 and use explicit existing-net syntax for resets.

### Required successful clock configuration: 50 MHz

The first DNN build at 100 MHz failed setup timing: worst slack -0.832 ns,
with the worst path in the first dense layer. The user rebuilt at 50 MHz
successfully and subsequently passed the board test.

In the Linux copy of `vivado/build.tcl`, ensure:

```tcl
CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {50}
```

All AXI automation clock descriptions must likewise use:

```tcl
"/ps7/FCLK_CLK0 (50 MHz)"
```

IMPORTANT: The locally generated scripts originally requested 100 MHz; do not
assume a newly copied script already contains the Linux-side clock edit.
Retain the successful 50 MHz settings when rebuilding. The core synthesized
for a 10 ns target can be operated at 50 MHz without an HLS rebuild.

Review `build/timing_summary.rpt`: setup, hold, pulse width, unconstrained
paths, and warnings. Do not bypass the setup timing guard. The board preset
reported negative DDR DQS skew warnings; these were not modified or resolved
by the FPGA functional test and should remain documented for follow-up.

Successful export produces matching:

```text
overlay/dnn_stream_z1.bit
overlay/dnn_stream_z1.hwh
```

## 9. Test on the physical PYNQ-Z1

Open the board's Jupyter server in your browser using its network address
and the port configured by the PYNQ image. Create a new folder anywhere
appropriate under Jupyter; no pre-existing overlay directory is required.
Upload these five files into the SAME folder:

```text
dnn_stream_z1.bit
dnn_stream_z1.hwh
inputs.npz
golden_bits.txt
pynq_z1_dnn_deploy.ipynb
```

The first two come from `overlay/`, the vectors from `vectors/`, and the
notebook from [pynq_z1_dnn_deploy/](pynq_z1_dnn_deploy/pynq_z1_dnn_deploy.ipynb). Run the notebook ON THE BOARD,
not in the desktop Jupyter server.

The notebook supports modern `pynq.allocate` and the older `Xlnk.cma_array`
API needed by the board image used in this project. It checks small batches,
then processes all vectors in 64-jet batches. On timeout, retain DMA buffers
and reload the overlay before retrying; never release memory still used by DMA.

Verified success message:

```text
All FPGA outputs exactly match HLS C simulation: 1024 jets
```

Keep the .bit/.hwh, frozen firmware, vectors and references from a successful
build together. An arbitrary mixture of outputs from different builds is not
valid. Treat floating-point accuracy and deployment consistency as separate
checks.

## 10. Process more jets

The FPGA is not limited to 1,024 jets. That is only the initial vector sample.
Keep 64-jet DMA batches initially and process a larger sample batch by batch.

`prepare.py` currently uses `[:1024]`. For a larger comparison sample:

1. Choose a fresh workflow copy so snapshot overwrite protection remains intact.
2. Increase the sample limit and regenerate its input vectors.
3. Regenerate golden outputs through HLS C simulation using the SAME frozen model.
4. Upload the new inputs/reference files and rerun the board notebook.

The current build script runs synthesis/co-simulation/export as well; these
extra steps are unnecessary solely for new input data. A C-simulation-only
run can stop after `csim_design` once references are generated.

No new bitstream is needed if weights, architecture, precision, interface and
feature order remain unchanged. New raw HDF5 data must first undergo exactly
the saved feature construction, imputation and scaling. Exclude jets without
valid tracks as in training. Check scaled input range before fixed-point encoding.

## Next measurements

- Compare floating-point and FPGA AUC and light-jet rejection.
- Report separate b/c efficiencies and test flavour composition.
- Evaluate quantization with a predetermined performance budget.
- Distinguish DNN core latency from Python/DMA round-trip time; notebook timing
  includes polling and transfer overhead.
- Optimize throughput, resource usage or clock speed only after preserving
  the working 50 MHz baseline.
# FastMLTutorial
