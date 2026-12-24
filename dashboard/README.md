# Live Multicore MESI Simulator

Double-click `run_dashboard.bat`. The local simulator opens at `http://127.0.0.1:8765` in Chrome when available. Keep the terminal open while using it. Press Ctrl+C to stop the server.

Python 3, Icarus Verilog and VVP are required. The runner checks `C:\msys64\ucrt64\bin` and then PATH. You can also start it with `python dashboard/server.py` from the project root.

Choose a simulation mode and select Compile or Run Simulation. Run All Tests executes the regression sequentially. Run Performance Test runs the benchmark. Open the console for compiler and simulator output.

Playback uses recorded rising-edge samples from the completed Verilog run. Play, Pause, Step, Reset and the speed selector control this recording. Reset Simulation clears the current results and recording. A new run starts the testbench from reset. The cache cards show the line focused by the cache or snoop at that sample. The coherence-only test uses cache clients, so it has no processor PCs. Full Regression displays the last traced benchmark system.

Timeline playback uses recorded simulation samples. Generated VCD files are stored in `generated` and leave the original project waveforms intact.
