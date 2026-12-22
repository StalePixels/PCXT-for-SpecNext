@ECHO OFF
PROMPT $P$G
PATH C:\FREEDOS
SET TEMP=C:\FREEDOS
REM The mouse is a serial mouse on COM1. The driver loads itself in UMB memory.
CTMOUSE /S1 /Y
