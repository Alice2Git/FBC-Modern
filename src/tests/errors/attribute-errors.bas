'' atribute '[...]': nume necunoscute, sintaxă greșită, poziții nepermise
''
'' Fiecare #print e urmat de eroarea cazului lui.

#print === unknown attribute ===
[no_such] function a1( ) as long
	return 1
end function

#print === unknown attribute, after a good one, with arguments ===
[deprecated, must_us( 3 )] sub a2( )
end sub

#print === must_use on SUB ===
[must_use] sub a3( )
end sub

#print === must_use on ENUM ===
[must_use] enum a4
	a4a
end enum

#print === must_use on a type alias ===
[must_use] type a5 as long

#print === inside TYPE: field, constructor, destructor, property, operator, static, const, visibility, anonymous UNION, nothing ===
type a6
	[must_use] x as long
	[deprecated] declare constructor( )
	[deprecated] declare destructor( )
	[deprecated] declare property p( ) as long
	[deprecated] declare operator cast( ) as long
	[deprecated] static s as long
	[deprecated] const c = 1
	[deprecated] private:
	y as long
	[deprecated] union
		z as long
	end union
	[deprecated]
end type

#print === inside ENUM: must_use, nothing ===
enum a7
	[must_use] a7a
	a7b, [deprecated]
end enum

#print === DIM, CONST, assignment, PRINT ===
[deprecated] dim a8 as long
[deprecated] const a9 = 1
[deprecated] a8 = 2
[deprecated] print "x"

#print === NAMESPACE, OPERATOR, CONSTRUCTOR ===
[deprecated] namespace a10
end namespace
[deprecated] operator + ( byref a as a6, byref b as a6 ) as a6
	return a
end operator
[deprecated] constructor a6( )
end constructor

#print === member body of a generic: the attribute goes on the DECLARE ===
type a11( of T )
	x as T
	declare function f( ) as T
end type
[must_use] function a11( of T ).f( ) as T
	return this.x
end function

#print === statement after THEN ===
if a8 then [deprecated] a8 = 1

#print === duplicated, in one list and in two ===
[deprecated, deprecated] sub a12( )
end sub
[deprecated] [Deprecated( "x" )] sub a13( )
end sub

#print === arguments: not a string, none, two, one for must_use ===
[deprecated( 3 )] sub a14( )
end sub
[deprecated( )] sub a15( )
end sub
[deprecated( "x", "y" )] sub a16( )
end sub
[must_use( 1 )] function a17( ) as long
	return 1
end function

#print === missing closing parenthesis, empty list ===
[deprecated( "x" ] sub a18( )
end sub
[] sub a19( )
end sub

#print === parameter ===
sub a20( [deprecated] byval x as long )
end sub

#print === end of file ===
[deprecated]
