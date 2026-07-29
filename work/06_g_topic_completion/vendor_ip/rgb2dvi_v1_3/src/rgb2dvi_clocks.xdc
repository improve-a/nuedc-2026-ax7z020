### Clock constraints ###
# kGenerateSerialClk=false in the G design. PixelClk and SerialClk are both
# generated upstream by axi_dynclk (MMCM -> BUFIO/BUFR), so Vivado derives the
# relationship at that source. Creating SerialClk from PixelClk here is
# topologically false (there is no path between these sibling input ports) and
# produces Timing 38-249 while overriding the correctly propagated clock.
