@echo off
cd /d "e:\Mohit Kikani - SBT Client Project Work\project\mitra-calling-app"
echo BUILD_START > _bat_out.txt
npm run build >> _bat_out.txt 2>&1
echo BUILD_EXIT_%ERRORLEVEL% >> _bat_out.txt
echo UNIT_START >> _bat_out.txt
npm run test:unit >> _bat_out.txt 2>&1
echo UNIT_EXIT_%ERRORLEVEL% >> _bat_out.txt
echo DONE >> _bat_out.txt
