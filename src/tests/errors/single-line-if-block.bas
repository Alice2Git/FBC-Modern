'' Un bloc deschis într-un IF pe un singur rând trebuie închis pe rândul acela
''
'' Eroarea e pe rândul IF-ului și spune ce lipsește; ce urmează după bloc se
'' compilează mai departe.

dim as long a = 1

#print === one line, closed: no error ===
if a then for i as long = 1 to 3 : print i : next
if a then do : a = 0 : loop while a else scope : print a : end scope

#print === FOR ===
if a then for i as long = 1 to 3
next

#print === DO, inside a multi-line IF ===
if a then
	if a then do
	loop
end if

#print === ELSE part ===
if a then print 1 else while a
wend

#print === two blocks ===
if a then scope : do
loop
end scope

#print === SELECT ===
if a then select case a
end select

#print === WITH ===
type U
	v as long
end type
dim as U x
if a then with x
end with

#print === IF ===
if a then if a then
end if

#print === STATIC IF ===
if a then static if 1 then
end if

#print === in a procedure ===
sub S( )
	dim as long b
	if b then scope
	print b
end sub

#print === still in the main program ===
notdeclared = 1
