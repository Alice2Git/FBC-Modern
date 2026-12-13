' TEST_MODE : COMPILE_AND_RUN_OK

#cmdline "-exx"

'' gas64 -exx: a method reading member arrays in an andalso/orelse chain, then
'' in a long double expression, crashed.  The early RETURN jumped to the exit
'' label while a branch mark was pending, so the backend kept the old room
'' states; at a later bound-check label it stored a register AGAIN that a call
'' had clobbered since, over its correctly spilled value.  (Found by Geom2DKit.)

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

type T
	as double X(any), Y(any)
	declare function Covers( byval j as long, byval a as long, byval k as long, byval c as long ) as boolean
end type

function T.Covers( byval j as long, byval a as long, byval k as long, byval c as long ) as boolean
	dim as double px = X(j), py = Y(j)
	if (px = X(a) andalso py = Y(a)) orelse (px = X(k) andalso py = Y(k)) orelse _
			(px = X(c) andalso py = Y(c)) then return false
	dim d3 as double = (px - X(a)) * (Y(c) - Y(a)) - (X(c) - X(a)) * (py - Y(a))
	return d3 <> 12345
end function

dim s as T
redim s.X(3), s.Y(3)
s.X(0) = 0 : s.Y(0) = 0
s.X(1) = 4 : s.Y(1) = 0
s.X(2) = 0 : s.Y(2) = 4
s.X(3) = 1 : s.Y(3) = 1
assert_( s.Covers( 3, 0, 1, 2 ) = true )
assert_( s.Covers( 0, 0, 1, 2 ) = false )
