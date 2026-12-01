
App :: struct 
{
	Width: u32;
	Height: u32;
	Window: *GLFWwindow;
	MainCamera: Camera;
	ECS: EntityComponentSystem;
	LastX: float32;
	LastY: float32;
	WireframeMode: bool;
	CursorDisabled: bool;
	HoversMainViewport: bool;
	Settings: AppSettings;
}

AppSettings :: struct
{
	MSAASamples: u32;
}

AppInit :: (self: *App)
{
	self.Width = 1080;
	self.Height = 720;
	self.WireframeMode = false;
	self.CursorDisabled = true;

	glfwWindowHint(GLFW_CONTEXT_VERSION_MAJOR, 4);
	glfwWindowHint(GLFW_CONTEXT_VERSION_MINOR, 6);
	glfwWindowHint(GLFW_OPENGL_PROFILE, GLFW_OPENGL_CORE_PROFILE);
	glfwWindowHint(GLFW_RESIZABLE, GLFW_TRUE);

	self.Window = glfwCreateWindow(xx self.Width, xx self.Height, "Window", null, null);

	glfwMakeContextCurrent(self.Window);

	gl_load(*gl, glfwGetProcAddress.(*void));

	glfwSetWindowUserPointer(self.Window, self);
	glfwSetFramebufferSizeCallback(self.Window, _FramebufferCallback);
	glfwSetCursorPosCallback(self.Window, _CursorPosCallback);
	glfwSetKeyCallback(self.Window, _KeyCallback);
	glfwSetMouseButtonCallback(self.Window, _MouseButtonCallback);

	glViewport(0, 0, self.Width, self.Height);
	glfwSetInputMode(self.Window, GLFW_CURSOR, GLFW_CURSOR_DISABLED);

	CameraInit(*self.MainCamera, Vector3.{ 0.0, 0.0, 3.0 });
	
	lastX, lastY: float64;
	glfwGetCursorPos(self.Window, *lastX, *lastY);
	self.LastX = cast(float32) lastX;
	self.LastY = cast(float32) lastY;
	
	msaaSamples: s32 = 0;
	glGetIntegerv(GL_MAX_SAMPLES, *msaaSamples);
	self.Settings.MSAASamples = cast(u32) msaaSamples;
}

_MouseButtonCallback :: (window: *GLFWwindow, button: s32, action: s32, mods: s32) #c_call
{
	io := GetIO();
	app := cast(*App) glfwGetWindowUserPointer(window);

	if io.WantCaptureMouse && !app.HoversMainViewport
		return;

	if button == GLFW_MOUSE_BUTTON_LEFT && action == GLFW_PRESS
	{
		if !app.CursorDisabled
		{
			glfwSetInputMode(window, GLFW_CURSOR, GLFW_CURSOR_DISABLED);
			app.CursorDisabled = true;
		}
	}
}

_KeyCallback :: (window: *GLFWwindow, key: s32, scancode: s32, action: s32, mods: s32) #c_call
{
	app := cast(*App) glfwGetWindowUserPointer(window);

	if key == GLFW_KEY_ESCAPE && action == GLFW_PRESS
	{
		if app.CursorDisabled
		{
			glfwSetInputMode(window, GLFW_CURSOR, GLFW_CURSOR_NORMAL);
			app.CursorDisabled = false;
		}
	}

	if key == GLFW_KEY_F1 && action == GLFW_PRESS
	{
		app.WireframeMode = !app.WireframeMode;

		if app.WireframeMode
			glPolygonMode(GL_FRONT_AND_BACK, GL_LINE);
		else
			glPolygonMode(GL_FRONT_AND_BACK, GL_FILL);
	}
}

_CursorPosCallback :: (window: *GLFWwindow, xOffset: float64, yOffset: float64) #c_call
{
	app := cast(*App) glfwGetWindowUserPointer(window);

	if (!app.CursorDisabled)
	{
		app.LastX = cast(float32) xOffset;
		app.LastY = cast(float32) yOffset;

		return;
	}
	
	push_context 
	{
		CameraProcessMouse(*app.MainCamera, cast(float32) (xOffset - app.LastX), cast(float32) (app.LastY - yOffset));
	}

	app.LastX = cast(float32) xOffset;
	app.LastY = cast(float32) yOffset;
}

_FramebufferCallback :: (window: *GLFWwindow, width: s32, height: s32) #c_call
{
	app := cast(*App) glfwGetWindowUserPointer(window);

	glViewport(0, 0, xx width, xx height);

	app.Width = xx width;
	app.Height = xx height;
}


#import, file "Camera.jai";
#import, file "../libs/glfw/module.jai";

