using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using P = System.IntPtr;

static class CompileShaders
{
    const int OptimizationLevel3 = 1 << 15;

    [DllImport("d3dcompiler_47.dll")]
    static extern int D3DCompile(byte[] source, UIntPtr length, string name, P defines, P include, string entry,
                                 string profile, int flags, int flags2, out P code, out P errors);

    delegate P BlobMethod(P blob);

    static P Call(P blob, int slot)
    {
        var method = Marshal.ReadIntPtr(Marshal.ReadIntPtr(blob), slot * P.Size);
        return ((BlobMethod)Marshal.GetDelegateForFunctionPointer(method, typeof(BlobMethod)))(blob);
    }

    static void Compile(string name, string source)
    {
        byte[] bytes = Encoding.UTF8.GetBytes(source);
        P code, errors;
        int result = D3DCompile(bytes, (UIntPtr)bytes.Length, name, P.Zero, P.Zero, "main", "cs_5_0",
                                OptimizationLevel3, 0, out code, out errors);
        try
        {
            if (errors != P.Zero) Console.Error.WriteLine(Marshal.PtrToStringAnsi(Call(errors, 3)));
            Marshal.ThrowExceptionForHR(result);
            var data = new byte[Call(code, 4).ToInt32()];
            Marshal.Copy(Call(code, 3), data, 0, data.Length);
            File.WriteAllBytes(name + ".cso", data);
        }
        finally
        {
            if (code != P.Zero) Marshal.Release(code);
            if (errors != P.Zero) Marshal.Release(errors);
        }
    }

    static void Main()
    {
        string prism = File.ReadAllText("../shaders/Prism.hlsl");
        string corners = File.ReadAllText("../shaders/Corners.hlsli");
        string gaussian = File.ReadAllText("../shaders/Gaussian.hlsl");
        Compile("Prism", prism.Replace("#include \"Corners.hlsli\"", corners));
        Compile("Gaussian", gaussian);
        Compile("Down2x", "#define DOWN2X 1\n" + gaussian);
    }
}
