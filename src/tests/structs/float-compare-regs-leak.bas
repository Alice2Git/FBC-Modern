' TEST_MODE : COMPILE_AND_RUN_OK

'' -gen gas64: a float comparison with a field read through a pointer,
'' 'ucomisd xmm2, 24[r11]', did not free r11 (reg_freeable did not know
'' ucomisd / ucomiss), and the register state was reset only at the start of
'' the module, so the busy registers leaked into the next procs.  Those procs
'' "saved" the dead registers before their first call and later read a live
'' value from a dead register's slot: here 'UpDir() * k' was stored at one
'' slot and '+' read another, a garbage pointer -> access violation in ZoomAt.
'' (Found by View3DKit, bugs/b01.  With -exx the code differs and it did not
'' crash; the suite's default flags have no -exx.)

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

type Vec3
	as double x, y, z
	declare constructor()
	declare constructor(byval x as double, byval y as double, byval z as double)
	declare const function Length() as double
end type
constructor Vec3()
end constructor
constructor Vec3(byval x_ as double, byval y_ as double, byval z_ as double)
	x = x_ : y = y_ : z = z_
end constructor
const function Vec3.Length() as double
	return sqr(x * x + y * y + z * z)
end function
operator * (byref a as const Vec3, byval k as double) as Vec3
	return Vec3(a.x * k, a.y * k, a.z * k)
end operator
operator + (byref a as const Vec3, byref b as const Vec3) as Vec3
	return Vec3(a.x + b.x, a.y + b.y, a.z + b.z)
end operator
function Cross(byref a as const Vec3, byref b as const Vec3) as Vec3
	return Vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
end function
type BBox3
	as Vec3 Min, Max
	as boolean HasPoints
	declare const function Size() as Vec3
end type
const function BBox3.Size() as Vec3
	return Vec3(Max.x - Min.x, Max.y - Min.y, Max.z - Min.z)
end function

type Cam
	as Vec3 Target
	as double Distance = 1000
	as double Yaw = -1.0471975511965976
	as double Pitch = 0.5235987755982988
	as double FovY = 0.7853981633974483
	as boolean Ortho
	as double OrbitSpeed = 0.01
	as double MinDistance
	declare const function BackDir() as Vec3
	declare const function RightDir() as Vec3
	declare const function UpDir() as Vec3
	declare const function UnitsPerPixel(byval viewH as long) as double
	declare sub Zoom(byval factor as double)
	declare sub SetZoomLimit(byref box as const BBox3, byval fraction as double = 1/2000)
	declare sub ZoomAt(byval factor as double, byval x as double, byval y as double, _
		byval viewW as long, byval viewH as long)
end type

const function Cam.BackDir() as Vec3
	dim as double cp = cos(Pitch)
	return Vec3(cp * cos(Yaw), cp * sin(Yaw), sin(Pitch))
end function
const function Cam.RightDir() as Vec3
	return Vec3(-sin(Yaw), cos(Yaw), 0)
end function
const function Cam.UpDir() as Vec3
	return Cross(BackDir(), RightDir())
end function
const function Cam.UnitsPerPixel(byval viewH as long) as double
	if viewH < 1 then viewH = 1
	return 2 * Distance * tan(FovY * 0.5) / viewH
end function
'' 'if Distance < MinDistance' compares two fields through 'this': ucomisd with r11
sub Cam.Zoom(byval factor as double)
	if factor <= 0 then exit sub
	Distance *= factor
	if Distance < MinDistance then Distance = MinDistance
	if Distance < 1e-6 then Distance = 1e-6
end sub
sub Cam.SetZoomLimit(byref box as const BBox3, byval fraction as double)
	MinDistance = 0
	if box.HasPoints = false orelse fraction <= 0 then exit sub
	MinDistance = box.Size().Length() * fraction
	if Distance < MinDistance then Distance = MinDistance
end sub
sub Cam.ZoomAt(byval factor as double, byval x as double, byval y as double, _
		byval viewW as long, byval viewH as long)
	if factor <= 0 then exit sub
	dim as double k = UnitsPerPixel(viewH)
	dim as Vec3 off = RightDir() * ((x - viewW * 0.5) * k) + UpDir() * ((viewH * 0.5 - y) * k)
	dim as double d0 = Distance
	Zoom(factor)
	dim as double f = Distance / d0
	Target = Target + off * (1 - f)
end sub

dim shared gCam as Cam
dim shared as long gWidth = 800, gHeight = 600

'' zoom at the centre of the view: the target does not move
gCam.ZoomAt(0.9, gWidth / 2, gHeight / 2, gWidth, gHeight)
assert_( abs( gCam.Distance - 900 ) < 1e-9 )
assert_( gCam.Target.Length() < 1e-9 )

'' zoom at a corner: the target moves towards it
gCam.ZoomAt(0.5, 0, 0, gWidth, gHeight)
assert_( abs( gCam.Distance - 450 ) < 1e-9 )
assert_( gCam.Target.Length() > 1 )

'' the zoom limit holds
dim as BBox3 box
box.Max = Vec3(2000, 0, 0)
box.HasPoints = true
gCam.SetZoomLimit(box, 0.5)
assert_( abs( gCam.MinDistance - 1000 ) < 1e-9 )
assert_( abs( gCam.Distance - 1000 ) < 1e-9 )
gCam.ZoomAt(0.1, 10, 10, gWidth, gHeight)
assert_( abs( gCam.Distance - 1000 ) < 1e-9 )
