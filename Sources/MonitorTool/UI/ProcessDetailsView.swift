import SwiftUI

struct ProcessDetailsView: View {
    @EnvironmentObject var sampler: MetricsSampler

    private let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .memory
        formatter.allowedUnits = [.useGB, .useMB, .useKB]
        return formatter
    }()

    var body: some View {
        VStack(spacing: 0) {
            header

            Divider()

            if sampler.isLoadingProcessDetails {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if sampler.processDetails.isEmpty {
                Text("暂无进程数据")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                processList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack {
            Text("按需采样，关闭窗口后不持续读取")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            Spacer()

            Button {
                if let mode = sampler.processDetailMode {
                    sampler.loadProcessDetails(sortMode: mode)
                }
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(sampler.isLoadingProcessDetails)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private var processList: some View {
        VStack(spacing: 0) {
            HStack {
                Text("进程")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("PID")
                    .frame(width: 46, alignment: .trailing)
                Text("CPU")
                    .frame(width: 52, alignment: .trailing)
                Text("内存")
                    .frame(width: 72, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            Divider()

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(sampler.processDetails) { process in
                        processRow(process)
                        Divider()
                            .padding(.leading, 14)
                    }
                }
            }
        }
    }

    private func processRow(_ process: ProcessStatus) -> some View {
        HStack(spacing: 10) {
            Text(process.name)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(process.pid)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 46, alignment: .trailing)

            Text(String(format: "%.1f%%", process.cpuPercent))
                .font(.system(size: 11, design: .monospaced))
                .frame(width: 52, alignment: .trailing)

            Text(byteFormatter.string(fromByteCount: Int64(process.memoryBytes)))
                .font(.system(size: 11, design: .monospaced))
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
