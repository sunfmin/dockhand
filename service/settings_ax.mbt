///|
/// Bind only the native AX reads and semantic press needed for this window.
/// Retain copied CF objects through one bounded command so array members and
/// the exact AX reference being pressed remain live until the process exits.
let settings_ax : String =
  #|import ctypes as ct
  #|access = 'Native Accessibility is unavailable for this caller or target. Use Standard Screen Sharing yourself. Do not grant broad access to SSH, Python or a terminal.'
  #|focus = 'Unlock and bring one System Settings > Desktop & Dock window forward. Clear sheets and menus, then rerun dockhand mac settings view dock.'
  #|
  #|def process_identity(pid,exe):
  #|    path = ct.create_string_buffer(4096)
  #|    proc = ct.CDLL('/usr/lib/libproc.dylib')
  #|    require(pid>0 and proc.proc_pidpath(pid,path,len(path))>0 and path.value==os.fsencode(exe),focus)
  #|    code, data = read('/bin/ps','-p',str(pid),'-o','uid=,ruid=,lstart=')
  #|    cols = data.decode().split(maxsplit=2)
  #|    require(code==0 and len(cols)==3 and cols[:2]==[str(uid)]*2,focus)
  #|    return pid,cols[2].strip()
  #|
  #|class Accessibility:
  #|    def __init__(self):
  #|        self.lib = ct.CDLL('/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices')
  #|        for name in ('CFBooleanGetValue','CFEqual','CFNumberGetValue','CFStringGetCString',
  #|                     'AXIsProcessTrusted','AXValueGetValue'):
  #|            getattr(self.lib,name).restype = ct.c_ubyte
  #|        self.strings = {}
  #|        require(self.lib.AXIsProcessTrusted(),access)
  #|        self.system = self.pointer('AXUIElementCreateSystemWide')
  #|        require(self.lib.AXUIElementSetMessagingTimeout(self.system,ct.c_float(1))==0,access)
  #|
  #|    def pointer(self,name,*args):
  #|        call = getattr(self.lib,name)
  #|        call.restype = ct.c_void_p
  #|        ptr = call(*args)
  #|        require(ptr,access)
  #|        return ct.c_void_p(ptr)
  #|
  #|    def string(self,text):
  #|        if text not in self.strings:
  #|            self.strings[text] = self.pointer('CFStringCreateWithCString',None,text.encode(),0x08000100)
  #|        return self.strings[text]
  #|
  #|    def copied(self,name,*args):
  #|        ptr = ct.c_void_p()
  #|        code = getattr(self.lib,name)(*args,ct.byref(ptr))
  #|        if code in (-25205,-25212) and name=='AXUIElementCopyAttributeValue':
  #|            return None
  #|        require(code==0 and ptr.value,access if code==-25211 else focus)
  #|        return ptr
  #|
  #|    def check(self,obj,kind):
  #|        require(obj and self.lib.CFGetTypeID(obj)==getattr(self.lib,kind+'GetTypeID')(),focus)
  #|        return obj
  #|
  #|    def array(self,arr,kind):
  #|        n = self.lib.CFArrayGetCount(self.check(arr,'CFArray'))
  #|        require(0<=n<=1024,focus)
  #|        return [self.check(self.pointer('CFArrayGetValueAtIndex',arr,ct.c_long(i)),kind) for i in range(n)]
  #|
  #|    def get(self,node,key):
  #|        obj = self.copied('AXUIElementCopyAttributeValue',node,self.string('AX'+key))
  #|        if obj is None:
  #|            return None
  #|        if key in ('FocusedWindow','FocusedApplication'):
  #|            return self.check(obj,'AXUIElement')
  #|        if key in ('Children','Windows'):
  #|            return self.array(obj,'AXUIElement')
  #|        if key=='Value' and self.lib.CFGetTypeID(obj)==self.lib.CFNumberGetTypeID():
  #|            value = ct.c_int()
  #|            require(self.lib.CFNumberGetValue(obj,3,ct.byref(value)),focus)
  #|            return value.value
  #|        if key in ('Frontmost','Main','Modal','Minimized','Enabled','Value'):
  #|            return bool(self.lib.CFBooleanGetValue(self.check(obj,'CFBoolean')))
  #|        buf = ct.create_string_buffer(1024)
  #|        require(self.lib.CFStringGetCString(self.check(obj,'CFString'),buf,ct.c_long(len(buf)),0x08000100),focus)
  #|        return buf.value.decode()
  #|
  #|    def pid(self,node):
  #|        pid = ct.c_int()
  #|        require(node and self.lib.AXUIElementGetPid(node,ct.byref(pid))==0,focus)
  #|        return pid.value
  #|
  #|    def window(self,node):
  #|        number = ct.c_uint()
  #|        require(self.lib._AXUIElementGetWindow(node,ct.byref(number))==0 and number.value,focus)
  #|        return number.value
  #|
  #|    def equal(self,a,b):
  #|        return a and b and self.lib.CFEqual(a,b)
  #|
  #|    def exposed(self,node):
  #|        # A hit test is evidence only. Never send an event at this point.
  #|        def pair(key,kind):
  #|            val = self.check(self.copied('AXUIElementCopyAttributeValue',node,self.string(key)),'AXValue')
  #|            out = (ct.c_double*2)()
  #|            require(self.lib.AXValueGetValue(val,kind,out),focus)
  #|            return out
  #|        actions = self.array(self.copied('AXUIElementCopyActionNames',node),'CFString')
  #|        require(any(self.equal(action,self.string('AXPress')) for action in actions),access)
  #|        x,y = pair('AXPosition',1)
  #|        w,h = pair('AXSize',2)
  #|        require(w>0 and h>0,focus)
  #|        hit = self.copied('AXUIElementCopyElementAtPosition',self.system,ct.c_float(x+w/2),ct.c_float(y+h/2))
  #|        return self.equal(hit,node)
  #|
  #|    def press(self,node):
  #|        return self.lib.AXUIElementPerformAction(node,self.string('AXPress'))==0
