@ECHO OFF
PROMPT $P$G
PATH C:\FREEDOS
SET TEMP=C:\FREEDOS
REM A PS/2 mouse, or else a serial mouse on COM1. The driver loads itself in UMB memory.
CTMOUSE /P /S1 /Y
