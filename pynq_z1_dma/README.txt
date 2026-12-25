PYNQ-Z1 AXI DMA + HLS tutorial adaptation

Purpose: send uint32 words from Python/DDR through AXI DMA to a streaming
add-five core and back. Arithmetic wraps modulo 2^32. This is a communication
smoke test, not the DNN accelerator.

Based on the architecture explained by Cathal McCabe:
https://discuss.pynq.io/t/tutorial-using-a-hls-stream-ip-with-dma-part-1-hls-design/3344
https://discuss.pynq.io/t/tutorial-using-a-hls-stream-ip-with-dma-part-2-vivado-design/3345
https://discuss.pynq.io/t/tutorial-using-a-hls-stream-ip-with-dma-part-3-using-the-hls-ip-from-pynq/3346
These are newly written example sources, not copied prebuilt Z2 hardware.

STATUS: Prepared for PYNQ-Z1 / AMD 2026.2. Not synthesized or hardware-tested
on the Mac. Vivado automation and PYNQ metadata/driver compatibility must be
validated on your Linux tools and board image. No bitstream is supplied.

LINUX BUILD
1. Copy this directory to Linux; source AMD 2026.2 environment settings.
2. Obtain Digilent board definitions:
   git clone https://github.com/Digilent/vivado-boards.git
   Confirm new/board_files contains pynq-z1. If this version of the board
   repository lacks it, obtain the official PYNQ-Z1 definition from Digilent.
3. From this tutorial directory:
   vitis_hls -f hls/build_hls.tcl
   This runs C simulation, synthesis, RTL co-simulation, and IP export.
   If 2026.2 only exposes the unified vitis launcher, use its documented
   legacy HLS Tcl mode (vitis-run --mode hls --tcl hls/build_hls.tcl), if
   available. Check vitis-run --help on your installation.
4. Build:
   vivado -mode batch -source vivado/build.tcl -tclargs /absolute/path/to/vivado-boards/new/board_files
5. Review warnings, validate_bd_design, timing_summary.rpt and any unconstrained
   paths. Do not deploy if timing fails. build.tcl rejects negative setup slack;
   manually review hold/pulse-width timing and clock interaction as well.
6. Copy overlay/stream_add_z1.bit and overlay/stream_add_z1.hwh together, with
   notebook/pynq_z1_dma_test.ipynb, to the same directory on your PYNQ-Z1.
7. Boot the board's PYNQ image and run the notebook in its Jupyter server.
   The desktop Python environment cannot control the physical overlay.

The board preset matters: Z1 and Z2 use the same FPGA part but different
board-level DDR/MIO settings. Never substitute the original Z2 bitstream.
If AXI automation reports a clock error, inspect the block design and connect
all AXI/DMA/HLS clocks to ps7/FCLK_CLK0 and their active-low resets to the same
proc_sys_reset peripheral_aresetn. DMA AXI masters reach DDR via S_AXI_HP0;
control slaves connect to M_AXI_GP0. DMA interrupts are unused in this example.

The on-board test checks 1, 17, 1024 and 4096 words, overflow, and repeated
transactions. On timeout, inspect DMA status and reload the overlay before
retrying; do not free DMA buffers while transfers may still be active.
Once this passes, replace the arithmetic with a defined DNN stream wrapper.
