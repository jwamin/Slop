#if !targetEnvironment(simulator)
  import Metal

  /// The allocations the queue keeps resident. Metal 4 has no implicit residency.
  ///
  /// Call `commit()` after changes, and only remove allocations the GPU has finished with.
  final class Residency {
    let set: any MTLResidencySet

    init(device: any MTLDevice) throws {
      let descriptor = MTLResidencySetDescriptor()
      descriptor.label = "FMRender"
      descriptor.initialCapacity = 32
      set = try device.makeResidencySet(descriptor: descriptor)
    }

    func add(_ allocation: any MTLAllocation) {
      set.addAllocation(allocation)
    }

    func remove(_ allocation: any MTLAllocation) {
      set.removeAllocation(allocation)
    }

    func commit() {
      set.commit()
    }

    /// Creates a CPU-writable buffer of at least one byte and adds it to the set.
    func makeBuffer(device: any MTLDevice, length: Int, label: String) throws -> any MTLBuffer {
      guard
        let buffer = device.makeBuffer(length: max(length, 16), options: .storageModeShared)
      else { throw RendererError.creationFailed(label) }
      buffer.label = label
      add(buffer)
      return buffer
    }

    /// Creates a resident buffer holding `values`.
    func makeBuffer<T: BitwiseCopyable>(
      device: any MTLDevice, values: [T], label: String
    ) throws -> any MTLBuffer {
      let buffer = try makeBuffer(
        device: device, length: values.count * MemoryLayout<T>.stride, label: label)
      values.withUnsafeBytes { bytes in
        if let base = bytes.baseAddress {
          buffer.contents().copyMemory(from: base, byteCount: bytes.count)
        }
      }
      return buffer
    }
  }
#endif
