'' A CONST UDT passed to a STRING parameter through a non-CONST CAST operator:
'' error 276 is reported, and compilation must go on to the next error instead
'' of crashing (the failed cast call left a NULL argument).  Found by CryptoKit.

type B
	as string d
	declare operator cast( ) as string
end type

operator B.cast( ) as string
	return d
end operator

sub P( byref s as const string )
end sub

sub Test( byref k as const B )
	#print "1 error:"
	P( k )
	#print "1 error:"
	dim as string s = k
end sub
