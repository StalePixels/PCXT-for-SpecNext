PCXT 8088 PC FOR THE ZX SPECTRUM NEXT

An 8088 PC that boots FreeDOS from the Next's SD card.

The PC uses the whole SD card, and DOS can write to every file on it. Make a copy of your card first. The card must be larger than 504 MB.

1. PUT FREEDOS ON THE CARD

bootdrive.zip has the FreeDOS files. They go in the root of the card. In NextBASIC:

CD "C:/"
.UNZIP /home/pcxt/bootdrive.zip

If you installed PCXT in another directory, use that path.

2. INSTALL THE CORE

SPUN puts the core in /machines/pcxt. Hold C during a hard reset. Choose a free slot, press SPACE, choose PCXT and press ENTER. Then press ENTER on the slot to start it.

3. IN THE PC

DRIVE opens the menu, and DRIVE again closes it.
RESET: a short press restarts the PC. Hold it for a second and release it to go back to the Next.
SYMBOL SHIFT types the symbols on the keys. EXTEND is Ctrl and GRAPH is Alt.

Wait for the DOS prompt before you reset or switch off. Do not run SYS, FDISK or FORMAT on the card.

SOURCE AND LICENCES

https://github.com/StalePixels/PCXT-for-SpecNext

The core is GPL version 3. CREDITS.TXT and NOTICES.TXT in /machines/pcxt name everyone. The source of the FreeDOS programs is freedos-sources.zip, in the 0.1.0 release at that address.
