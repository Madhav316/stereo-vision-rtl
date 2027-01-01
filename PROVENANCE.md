# Import record
Tags m1 and m2 reconstruct the two supplied milestones. Tag m2-dv adds the independent audit against unchanged M2 logic. These are local import commits, not historical author dates. The M1 directory was compared recursively against the M2 embedded copy. Both ZIP hashes matched the independent frozen manifest. The standalone M1 RTL has its own simulation. The independent audit targets M2.

Archive SHA-256 values for optional external comparison
~~~
876446d25a9dff5bca41aaead32e7de4829da1e88f2a51a1cc8c243543e597b9  StereoVision-DV.zip
eda1faa6e34f591411ba6cf16db6e9ebe9af98d8d60732990e6ff34a120b4a73  StereoVision-M1.zip
43ff816e37e73d764e496bc538990152482b64ee45f91c8ad4485e264dad0971  StereoVision-M2.zip
~~~

The audit runner now reads the checked-in files. The independent testbench, monitor, oracle and step properties are byte-identical to their originals. The runner and README were adapted to the repository layout. No generated traces or tool installations are tracked. Run `sha256sum -c dv/BASELINE.sha256` at the root. A change to a pinned source invalidates the historical comparison. Preserve this tag and review new hashes and proof assumptions in a separate commit for a changed DUT.
