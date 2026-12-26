'' reflection: static if, static for each, hasattr, attrof, issame și atributele
'' declarate în program, scrise greșit
''
'' Fiecare #print e urmat de eroarea cazului lui.

type Text attribute
	Value as string
end type

type Num attribute
	A as long
	B as string = "b"
end type

#print === attribute: fields that cannot be constants, no text, duplicates, no type ===
type Bad attribute
	p as long ptr
	q as string * 5
	r as long = "x"
	u as string = 3
	r as long
	s as
	t( 3 ) as long
end type

#print === attribute: already declared ===
type Num attribute
end type

#print === attribute: not a data type ===
dim d as Text
print sizeof( Text )

#print === attribute: arguments ===
enum E1
	[Text] a1
	[Text( 1 )] a2
	[Text( "x", "y" )] a3
	[Text( Nope = "x" )] a4
	[Text( Value = "x", Value = "y" )] a5
	[Num( B = "q" )] a6
	[Num( A = 1, 3 )] a7
	[Num( 1 ), Num( 2 )] a8
	[Nope.Num( 1 )] a9
	[Num( "s" )] a10
	[E1] a11
end enum

#print === attribute: only on enums ===
[Text( "x" )] sub s1( ) : end sub
[Text( "x" )] type T1 : a as long : end type

enum E
	aa
	[Text( "ok" )] bb
end enum

#print === static if: not a constant, a string, on one line, without THEN ===
sub t1( )
	dim as long x
	static if x then
	end if
	static if "a" then
	end if
	static if 1 then print 3
	static if 1
	end if
end sub

#print === static if: two ELSE, ELSEIF after ELSE ===
sub t2( )
	static if 1 then
	else
	else
	end if
	static if 0 then
	else
	elseif 1 then
	end if
end sub

#print === static for: header ===
sub t3( )
	static for each v in E
		nope
	next
	static for i as long = 1 to 3
		nope
	next
	static for each v in enumof( long )
		nope
	next
	static for each v in enumof( E ) print 1
	next
end sub

#print === static for: an error in the body is reported once ===
sub t4( )
	static for each v in enumof( E )
		nope1
	next
end sub

#print === static for: the variable ===
sub t5( )
	static for each v in enumof( E )
		print v
	next
	static for each v in enumof( E )
		print v.Nope
	next
	static for each v in enumof( E )
	next v
	print v.Name
end sub

#print === static for: EXIT FOR, CONTINUE FOR ===
sub t6( )
	for i as long = 1 to 3
		static for each v in enumof( E )
			exit for
		next
		static for each v in enumof( E )
			continue for
		next
	next
end sub

#print === static for: open IF, stray END IF ===
sub t7( )
	static for each v in enumof( E )
		if 1 then
	next
	static for each v in enumof( E )
		end if
	next
end sub

#print === attrof: missing attribute, unknown field, compiler attribute ===
sub t8( )
	static for each v in enumof( E )
		print attrof( v, Text ).Value
	next
	print attrof( E, Text ).Value
	print attrof( E, Num ).Nope
	print attrof( E, deprecated ).x
end sub

#print === hasattr: unknown attribute, unknown type ===
sub t9( )
	print hasattr( E, Nope )
	print hasattr( 3, Text )
end sub

#print === issame: one type ===
sub t10( )
	print issame( long )
end sub

#print === in a generic ===
function Name_( of T )( byval x as T ) as string
	static for each v in enumof( T )
		if( x = v.Value ) then return v.Nope
	next
	return ""
end function
print Name_( aa )
print Name_( 1.5 )

#print === attribute: not inside a procedure ===
sub t11( )
	type Local_ attribute
	end type
end sub

#print === static for: no NEXT ===
sub t12( )
	static for each v in enumof( E )
		nope
end sub

#print === static if: no END IF ===
sub t13( )
	static if 0 then
		nope
end sub

#print === end ===
nope_end
