PYNQ-Z1 DNN deployment workflow, prepared for AMD 2026.2

STATUS: Python/Tcl structural checks only. HLS synthesis, RTL cosimulation,
Vivado implementation, and board execution must run on your Linux/FPGA setup.
Reuses the latest DMA interconnect/clock fixes from the add-five design that
passed your board test. Do not overwrite that known-working baseline.

DIRECTORY: place this folder alongside notebook/ and outputs/ in FastML.

1. In the FastML hls4ml notebook, use the existing 21-32-16-1 model,
   ap_fixed<16,6>, Vitis backend, and project name fastml_dnn.
   Generate the project. Review its C++ versus PyTorch numerical performance.
   This workflow does not establish whether the model meets physics targets.

2. Activate fastml-hls on Linux, source AMD tool settings, then:
     cd /your/FastML/pynq_z1_dnn_deploy
     python prepare.py
   This freezes generated firmware and quantizes the first 1024 saved test
   jets. It refuses inputs outside [-32,32). No input dataset/retraining needed.
   It refuses to overwrite an existing snapshot. For a new model use a fresh
   workflow copy, with regenerated vectors and rebuilt matching overlay.

3. Build HLS:
     vitis_hls -f hls/build_hls.tcl
   If your installation uses the unified launcher, use the HLS Tcl invocation
   that worked for the add-five tutorial. The script runs C simulation,
   synthesis, RTL cosimulation and IP export. It writes vectors/golden_bits.txt.
   Do not continue after a failed simulation or cosimulation.
   Absolute include paths are used; avoid spaces in the Linux project path.

4. Build Vivado:
     vivado -mode batch -source vivado/build.tcl -tclargs /your/path/to/pynq-z1_board_files
   Review timing reports including hold/pulse-width checks and all warnings.
   DDR preset warnings from the previous design are not silently altered.
   Expected files: overlay/dnn_stream_z1.bit and overlay/dnn_stream_z1.hwh.

5. On PYNQ-Z1, create a separate Jupyter folder and upload together:
     overlay/dnn_stream_z1.bit
     overlay/dnn_stream_z1.hwh
     vectors/inputs.npz
     vectors/golden_bits.txt
     pynq_z1_dnn_deploy.ipynb
   Run the notebook ON THE BOARD. It supports allocate or old Xlnk buffers.
   Multiple batch sizes and repeated DMA transfers must match the C-simulation
   golden raw output bits exactly before using accuracy/timing results.

PROTOCOL
Input: 21 32-bit words per jet, lower 16 bits raw signed fixed-point <16,6>.
Host conversion: floor(scaled_feature * 1024), encoded in two's complement.
Output: 1 32-bit word per jet, low 16 bits raw fixed-point logit; upper bits zero.
TLAST is at the end of the entire batch, not every jet. Each transaction must
contain a positive integral number of jets. Malformed packets are unsupported.
No AXI-lite argument besides standard ap_start; wrapper loops until TLAST.
Golden generation compares the wrapper with a direct call to the same frozen
DNN core; it also checks sidebands and repeated packets. Board results are
compared to those exact bit patterns. This validates deployment consistency,
not floating-point accuracy or optimal numerical precision.

Feature construction/imputation/scaling remain on CPU. Test vectors are
already preprocessed. Never feed raw features to this accelerator. Preprocessing
objects and feature ordering remain in outputs/offline_algorithms_basic.

This initial sequential wrapper prioritizes correctness over throughput. DMA
round-trip timing includes Python polling; it is not core latency. Pipelining,
quantization-aware training and precision/resource optimization come later.
